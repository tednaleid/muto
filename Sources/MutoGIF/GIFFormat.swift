// ABOUTME: Builds the byte blocks of a GIF89a file: header, loop extension, frames and trailer.
// ABOUTME: Written from the GIF89a specification and the Netscape looping extension.

import MutoCore

/// One image in the file: a rectangle of palette indices with its own colour table.
struct GIFFrame {
    var left: Int
    var top: Int
    var width: Int
    var height: Int
    /// Includes the entry at `transparentIndex`, whose colour is never shown.
    var palette: [RGB]
    var indices: [UInt8]
    var transparentIndex: UInt8?
    var delayCentiseconds: Int

    /// One transparent pixel, which leaves the canvas as it is. It only takes up time.
    static let drawingNothing = GIFFrame(
        left: 0, top: 0, width: 1, height: 1, palette: [RGB(red: 0, green: 0, blue: 0)], indices: [0], transparentIndex: 0, delayCentiseconds: 0
    )
}

enum GIFFormat {
    static let trailer: [UInt8] = [0x3B]
    /// A frame's delay is written in 16 bits, so one frame lasts 655.35 seconds at most.
    static let longestDelayCentiseconds = 0xFFFF

    private static func word(_ value: Int) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8(value >> 8 & 0xFF)]
    }

    /// The signature and canvas size, with no global colour table: every frame carries its own.
    static func header(size: PixelSize, loopsForever: Bool) -> [UInt8] {
        var bytes = Array("GIF89a".utf8) + word(size.width) + word(size.height)
        bytes += [0x70, 0, 0]
        if loopsForever {
            bytes += [0x21, 0xFF, 0x0B] + Array("NETSCAPE2.0".utf8) + [0x03, 0x01, 0x00, 0x00, 0x00]
        }
        return bytes
    }

    /// The number of bits needed to index `count` colours. A colour table holds at least two.
    static func tableBits(forColorCount count: Int) -> Int {
        max(1, Int.bitWidth - max(count - 1, 0).leadingZeroBitCount)
    }

    static func frame(_ frame: GIFFrame, compressor: inout LZWCompressor) -> [UInt8] {
        // Disposal 1: the frame stays on the canvas, so later frames draw only what changes.
        let flags: UInt8 = 0x04 | (frame.transparentIndex == nil ? 0 : 0x01)
        var bytes: [UInt8] = [0x21, 0xF9, 0x04, flags]
        bytes += word(min(max(frame.delayCentiseconds, 0), longestDelayCentiseconds)) + [frame.transparentIndex ?? 0, 0x00]

        let bits = tableBits(forColorCount: frame.palette.count)
        bytes += [0x2C] + word(frame.left) + word(frame.top) + word(frame.width) + word(frame.height)
        bytes.append(0x80 | UInt8(bits - 1))
        for color in frame.palette { bytes += [color.red, color.green, color.blue] }
        bytes += [UInt8](repeating: 0, count: ((1 << bits) - frame.palette.count) * 3)

        let minimumCodeSize = max(2, bits)
        bytes.append(UInt8(minimumCodeSize))
        let codes = compressor.compress(frame.indices, minimumCodeSize: minimumCodeSize)
        var start = 0
        while start < codes.count {
            let length = min(255, codes.count - start)
            bytes.append(UInt8(length))
            bytes += codes[start..<start + length]
            start += length
        }
        bytes.append(0x00)
        return bytes
    }
}
