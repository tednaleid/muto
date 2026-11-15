// ABOUTME: Contract tests for Muto's own GIF encoder: can Apple's decoder read what it writes.
// ABOUTME: The unit tests use a reader written here; only a real decoder shows the file is a valid GIF.

import CoreGraphics
import Foundation
import ImageIO
import MutoCore
import MutoGIF
import Testing

private let size = PixelSize(width: 24, height: 16)

/// A flat background with a small square of another colour at `squareX`.
private func frame(squareX: Int) -> PixelBuffer {
    var bytes: [UInt8] = []
    for y in 0..<size.height {
        for x in 0..<size.width {
            let inSquare = (squareX..<squareX + 4).contains(x) && (4..<8).contains(y)
            bytes += inSquare ? [250, 220, 10, 255] : [20, 60, 160, 255]
        }
    }
    return PixelBuffer(size: size, bytes: bytes)!
}

/// Many colours, so the frame needs a full palette and long LZW codes.
private func noisy(seed: UInt32) -> PixelBuffer {
    var state = seed
    let bytes = (0..<size.pixelCount * 4).map { index -> UInt8 in
        state = state &* 1_664_525 &+ 1_013_904_223
        return index % 4 == 3 ? 255 : UInt8(state >> 24)
    }
    return PixelBuffer(size: size, bytes: bytes)!
}

private func write(_ frames: [(PixelBuffer, delay: Double)], loopsForever: Bool) throws -> CGImageSource {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-own-\(UUID().uuidString).gif")
    defer { try? FileManager.default.removeItem(at: url) }
    let settings = EncodeSettings(size: size, frameCount: frames.count, loopsForever: loopsForever, quality: 100)
    var session = try MutoGIFEncoder().makeSession(settings: settings, output: url)
    for (buffer, delay) in frames {
        try session.append(buffer, delay: Time(seconds: delay))
    }
    try session.finish()
    let data = try Data(contentsOf: url)
    return try #require(CGImageSourceCreateWithData(data as CFData, nil))
}

private func gifProperties(_ properties: CFDictionary?) -> [CFString: Any]? {
    (properties as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
}

/// The red, green and blue of one pixel of a decoded frame.
private func pixel(of source: CGImageSource, frame index: Int, x: Int, y: Int) throws -> [UInt8] {
    let image = try #require(CGImageSourceCreateImageAtIndex(source, index, nil))
    var bytes = [UInt8](repeating: 0, count: size.pixelCount * 4)
    let drawn = bytes.withUnsafeMutableBytes { storage -> Bool in
        guard let context = CGContext(
            data: storage.baseAddress, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: size.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        return true
    }
    try #require(drawn)
    let offset = (y * size.width + x) * 4
    return Array(bytes[offset..<offset + 3])
}

@Suite("Muto GIF encoder, read by ImageIO")
struct MutoGIFEncoderContractTests {
    @Test("ImageIO finds every frame, its delay and the canvas size")
    func framesAndDelays() throws {
        let source = try write([(frame(squareX: 2), 0.03), (frame(squareX: 8), 0.04), (frame(squareX: 14), 0.10)], loopsForever: true)
        #expect(CGImageSourceGetStatus(source) == .statusComplete)
        #expect(CGImageSourceGetCount(source) == 3)
        let delays = (0..<3).map { gifProperties(CGImageSourceCopyPropertiesAtIndex(source, $0, nil))?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? -1 }
        #expect(delays.map { Int(($0 * 100).rounded()) } == [3, 4, 10])
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(PixelSize(width: image.width, height: image.height) == size)
    }

    @Test("ImageIO reads loop count zero for looping forever")
    func loopCount() throws {
        let source = try write([(frame(squareX: 2), 0.04)], loopsForever: true)
        #expect(gifProperties(CGImageSourceCopyProperties(source, nil))?[kCGImagePropertyGIFLoopCount] as? Int == 0)
    }

    @Test("a frame that draws only what changed shows the earlier pixels through its untouched part")
    func composition() throws {
        let source = try write([(frame(squareX: 2), 0.04), (frame(squareX: 14), 0.04)], loopsForever: true)
        #expect(try pixel(of: source, frame: 1, x: 15, y: 5) == [250, 220, 10])
        #expect(try pixel(of: source, frame: 1, x: 3, y: 5) == [20, 60, 160])
        #expect(try pixel(of: source, frame: 1, x: 22, y: 14) == [20, 60, 160])
    }

    @Test("frames of many colours decode completely")
    func manyColors() throws {
        let source = try write([(noisy(seed: 1), 0.04), (noisy(seed: 2), 0.04)], loopsForever: false)
        #expect(CGImageSourceGetStatus(source) == .statusComplete)
        #expect(CGImageSourceGetCount(source) == 2)
        #expect(CGImageSourceGetStatusAtIndex(source, 1) == .statusComplete)
    }
}
