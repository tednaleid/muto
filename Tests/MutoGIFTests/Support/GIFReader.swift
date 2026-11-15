// ABOUTME: A small GIF reader for tests: parses a file and composes each frame onto the canvas.
// ABOUTME: Written from the GIF89a specification, independently of the encoder it checks.

import Foundation
import MutoCore

struct ReadFrame {
    var left: Int
    var top: Int
    var width: Int
    var height: Int
    var delayCentiseconds: Int
    var hasTransparency: Bool
    var paletteCount: Int
    /// The whole canvas after this frame is drawn: RGBA rows from the top. Alpha is 0 where nothing was ever drawn.
    var canvas: [UInt8]
}

struct ReadGIF {
    var signature: String
    var size: PixelSize
    /// Nil when the file has no loop extension.
    var loopCount: Int?
    var frames: [ReadFrame]
}

struct GIFReadError: Error, CustomStringConvertible {
    var description: String
}

/// Decodes GIF's variable-width LZW codes back to colour indices.
func lzwDecode(_ data: [UInt8], minimumCodeSize: Int) throws -> [UInt8] {
    let clear = 1 << minimumCodeSize
    let end = clear + 1
    var table: [[UInt8]] = []
    var codeSize = minimumCodeSize + 1
    var previous: [UInt8]?
    var output: [UInt8] = []
    var accumulator = 0
    var bitCount = 0
    var position = 0

    func freshTable() -> [[UInt8]] {
        (0..<clear).map { [UInt8($0)] } + [[], []]
    }
    table = freshTable()

    while true {
        while bitCount < codeSize {
            guard position < data.count else { throw GIFReadError(description: "LZW data ended before the end code") }
            accumulator |= Int(data[position]) << bitCount
            position += 1
            bitCount += 8
        }
        let code = accumulator & ((1 << codeSize) - 1)
        accumulator >>= codeSize
        bitCount -= codeSize

        if code == clear {
            table = freshTable()
            codeSize = minimumCodeSize + 1
            previous = nil
            continue
        }
        if code == end { return output }

        let entry: [UInt8]
        if code < table.count {
            entry = table[code]
        } else if code == table.count, let previous {
            entry = previous + [previous[0]]
        } else {
            throw GIFReadError(description: "LZW code \(code) is not in the table of \(table.count)")
        }
        output += entry
        if let previous, table.count < 4096 {
            table.append(previous + [entry[0]])
            if table.count == (1 << codeSize), codeSize < 12 { codeSize += 1 }
        }
        previous = entry
    }
}

struct GIFReader {
    private let bytes: [UInt8]
    private var position = 0

    static func read(_ data: Data) throws -> ReadGIF {
        var reader = GIFReader(bytes: [UInt8](data))
        return try reader.readFile()
    }

    private init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    private mutating func byte() throws -> Int {
        guard position < bytes.count else { throw GIFReadError(description: "the file ended early") }
        defer { position += 1 }
        return Int(bytes[position])
    }

    private mutating func word() throws -> Int {
        let low = try byte()
        return low | (try byte() << 8)
    }

    private mutating func take(_ count: Int) throws -> [UInt8] {
        guard position + count <= bytes.count else { throw GIFReadError(description: "the file ended early") }
        defer { position += count }
        return Array(bytes[position..<position + count])
    }

    private mutating func subBlocks() throws -> [UInt8] {
        var data: [UInt8] = []
        while true {
            let length = try byte()
            if length == 0 { return data }
            data += try take(length)
        }
    }

    private struct Control {
        var delay = 0
        var transparentIndex: Int?
    }

    private mutating func readFile() throws -> ReadGIF {
        let signature = String(bytes: try take(6), encoding: .ascii) ?? ""
        let size = PixelSize(width: try word(), height: try word())
        let packed = try byte()
        _ = try take(2)
        var globalPalette: [UInt8] = []
        if packed & 0x80 != 0 { globalPalette = try take(3 << ((packed & 7) + 1)) }

        var gif = ReadGIF(signature: signature, size: size, loopCount: nil, frames: [])
        var canvas = [UInt8](repeating: 0, count: size.pixelCount * 4)
        var control = Control()
        while true {
            switch try byte() {
            case 0x3B:
                return gif
            case 0x21:
                try readExtension(control: &control, loopCount: &gif.loopCount)
            case 0x2C:
                gif.frames.append(try readImage(control: control, globalPalette: globalPalette, size: size, canvas: &canvas))
                control = Control()
            case let other:
                throw GIFReadError(description: "unknown block 0x\(String(other, radix: 16))")
            }
        }
    }

    private mutating func readExtension(control: inout Control, loopCount: inout Int?) throws {
        let label = try byte()
        let data = try subBlocks()
        if label == 0xF9, data.count == 4 {
            guard (Int(data[0]) >> 2) & 7 <= 1 else { throw GIFReadError(description: "this reader composes disposal 0 and 1 only") }
            control.delay = Int(data[1]) | Int(data[2]) << 8
            control.transparentIndex = data[0] & 1 != 0 ? Int(data[3]) : nil
        } else if label == 0xFF, data.count == 14, String(bytes: data[0..<11], encoding: .ascii) == "NETSCAPE2.0", data[11] == 1 {
            loopCount = Int(data[12]) | Int(data[13]) << 8
        }
    }

    private mutating func readImage(
        control: Control, globalPalette: [UInt8], size: PixelSize, canvas: inout [UInt8]
    ) throws -> ReadFrame {
        let left = try word()
        let top = try word()
        let width = try word()
        let height = try word()
        let packed = try byte()
        guard packed & 0x40 == 0 else { throw GIFReadError(description: "this reader does not handle interlacing") }
        let palette = packed & 0x80 != 0 ? try take(3 << ((packed & 7) + 1)) : globalPalette
        let minimumCodeSize = try byte()
        let indices = try lzwDecode(try subBlocks(), minimumCodeSize: minimumCodeSize)
        guard indices.count == width * height else {
            throw GIFReadError(description: "frame has \(indices.count) pixels, expected \(width * height)")
        }
        guard left + width <= size.width, top + height <= size.height else {
            throw GIFReadError(description: "frame lies outside the canvas")
        }
        for (offset, index) in indices.enumerated() where Int(index) != control.transparentIndex {
            guard Int(index) * 3 + 2 < palette.count else { throw GIFReadError(description: "index \(index) is outside the palette") }
            let target = ((top + offset / width) * size.width + left + offset % width) * 4
            canvas[target] = palette[Int(index) * 3]
            canvas[target + 1] = palette[Int(index) * 3 + 1]
            canvas[target + 2] = palette[Int(index) * 3 + 2]
            canvas[target + 3] = 255
        }
        return ReadFrame(
            left: left, top: top, width: width, height: height, delayCentiseconds: control.delay,
            hasTransparency: control.transparentIndex != nil, paletteCount: palette.count / 3, canvas: canvas
        )
    }
}
