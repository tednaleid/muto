// ABOUTME: A GIF encoder written for Muto from the GIF89a specification and published algorithms.
// ABOUTME: Each frame gets its own palette, is dithered, and draws only the pixels that changed.

import Foundation
import MutoCore

public enum GIFEncodeError: Error, CustomStringConvertible {
    case cannotCreate(URL)
    case wrongFrameSize(expected: PixelSize, got: PixelSize)
    case noFrames

    public var description: String {
        switch self {
        case .cannotCreate(let url):
            "cannot create \(url.path)"
        case .wrongFrameSize(let expected, let got):
            "frame is \(got.width)x\(got.height), but the output is \(expected.width)x\(expected.height)"
        case .noFrames:
            "a GIF needs at least one frame"
        }
    }
}

/// How the quality setting, 1 to 100, turns into encoder behaviour.
struct Tuning: Equatable {
    /// A pixel is redrawn when any channel is further than this from the colour it was last drawn from.
    var changeThreshold: Int
    /// The share of colour error passed on to neighbouring pixels, in sixteenths.
    var ditherStrength: Int32

    init(quality: Int) {
        let shortfall = 100 - min(max(quality, 1), 100)
        // 2 at quality 100 matches gifski's file sizes on the sample clips. 5 at quality 90 is the largest value that tied gifski by eye.
        changeThreshold = min(12, 2 + shortfall * 3 / 10)
        ditherStrength = Int32(max(8, 16 - shortfall / 5))
    }
}

/// Alpha in the frames is ignored: every pixel is treated as opaque.
public struct MutoGIFEncoder: Encoder {
    public init() {}

    public func makeSession(settings: EncodeSettings, output: URL) throws -> any EncodeSession {
        guard FileManager.default.createFile(atPath: output.path, contents: nil),
              let handle = try? FileHandle(forWritingTo: output) else {
            throw GIFEncodeError.cannotCreate(output)
        }
        let header = Data(GIFFormat.header(size: settings.size, loopsForever: settings.loopsForever))
        try handle.write(contentsOf: header)
        return Session(size: settings.size, tuning: Tuning(quality: settings.quality), handle: handle, bytesWritten: header.count)
    }

    struct Session: EncodeSession {
        let size: PixelSize
        let tuning: Tuning
        let handle: FileHandle
        private(set) var bytesWritten: Int
        var compressor = LZWCompressor()
        /// For each pixel, the source colour it had when it was last drawn, as RGBA.
        var reference: [UInt8]?
        /// The newest frame is held back so that identical frames after it can lengthen its delay.
        var held: GIFFrame?

        mutating func append(_ frame: PixelBuffer, delay: Time) throws {
            guard frame.size == size else { throw GIFEncodeError.wrongFrameSize(expected: size, got: frame.size) }
            let centiseconds = Int((delay.seconds * 100).rounded())
            guard let region = changedRegion(of: frame.bytes, against: reference, size: size, threshold: tuning.changeThreshold) else {
                held?.delayCentiseconds += centiseconds
                return
            }
            try writeHeld()
            held = makeFrame(frame, drawing: region, delayCentiseconds: centiseconds)
            remember(frame.bytes, where: region)
        }

        mutating func finish() throws {
            guard held != nil else { throw GIFEncodeError.noFrames }
            try writeHeld()
            try handle.write(contentsOf: Data(GIFFormat.trailer))
            bytesWritten += GIFFormat.trailer.count
            try handle.close()
        }

        private mutating func writeHeld() throws {
            guard var frame = held else { return }
            // A frame can last no longer than its delay can count. The rest of a longer one is given to frames that draw nothing.
            var remaining = frame.delayCentiseconds
            repeat {
                frame.delayCentiseconds = min(remaining, GIFFormat.longestDelayCentiseconds)
                remaining -= frame.delayCentiseconds
                let data = Data(GIFFormat.frame(frame, compressor: &compressor))
                try handle.write(contentsOf: data)
                bytesWritten += data.count
                frame = .drawingNothing
            } while remaining > 0
            held = nil
        }

        private func makeFrame(_ frame: PixelBuffer, drawing region: ChangedRegion, delayCentiseconds: Int) -> GIFFrame {
            let maxColors = region.isSolid ? 256 : 255
            let colors = weightedColors(of: frame.bytes, drawing: region.mask, exactLimit: maxColors)
            var palette = choosePalette(colors, maxColors: maxColors)
            // The search for the nearest colour never sees the transparent entry, so no drawn pixel can land on it.
            var nearest = NearestColor(palette: palette)
            var transparentIndex: UInt8?
            if !region.isSolid {
                transparentIndex = UInt8(palette.count)
                palette.append(RGB(red: 0, green: 0, blue: 0))
            }
            let indices = indexPixels(
                of: frame, region: region, nearest: &nearest, transparentIndex: transparentIndex, strength: tuning.ditherStrength
            )
            return GIFFrame(
                left: region.left, top: region.top, width: region.width, height: region.height,
                palette: palette, indices: indices, transparentIndex: transparentIndex, delayCentiseconds: delayCentiseconds
            )
        }

        private mutating func remember(_ bytes: [UInt8], where region: ChangedRegion) {
            guard var updated = reference else {
                reference = bytes
                return
            }
            reference = nil
            for pixel in region.mask.indices where region.mask[pixel] {
                let offset = pixel * 4
                updated[offset] = bytes[offset]
                updated[offset + 1] = bytes[offset + 1]
                updated[offset + 2] = bytes[offset + 2]
            }
            reference = updated
        }
    }
}
