// ABOUTME: Contract tests for the ImageIO GIF encoder: what is in the file it writes.
// ABOUTME: Each assertion reads the written GIF back, which no fake could answer.

import Foundation
import ImageIO
import MutoAdapters
import MutoCore
import Testing

private func solid(_ size: PixelSize, red: UInt8, green: UInt8, blue: UInt8) -> PixelBuffer {
    PixelBuffer(size: size, bytes: (0..<size.pixelCount).flatMap { _ in [red, green, blue, 255] })!
}

private struct WrittenGIF {
    var frameCount: Int
    var size: PixelSize
    var delays: [Double]
    var loopCount: Int?
}

private func write(delays: [Double], loopsForever: Bool) throws -> WrittenGIF {
    let size = PixelSize(width: 8, height: 6)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).gif")
    defer { try? FileManager.default.removeItem(at: url) }
    let settings = EncodeSettings(size: size, frameCount: delays.count, loopsForever: loopsForever, quality: 90)
    var session = try ImageIOGIFEncoder().makeSession(settings: settings, output: url)
    for (index, delay) in delays.enumerated() {
        let shade = UInt8(index * 60)
        try session.append(solid(size, red: shade, green: 255 - shade, blue: 40), delay: Time(seconds: delay))
    }
    try session.finish()

    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    let count = CGImageSourceGetCount(source)
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let fileProperties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
    let gifProperties = fileProperties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
    let readDelays = (0..<count).map { index -> Double in
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        return gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? -1
    }
    return WrittenGIF(
        frameCount: count, size: PixelSize(width: image.width, height: image.height), delays: readDelays,
        loopCount: gifProperties?[kCGImagePropertyGIFLoopCount] as? Int
    )
}

@Suite("ImageIO GIF encoder")
struct ImageIOGIFEncoderTests {
    @Test("the file holds every appended frame at the given size")
    func framesAndSize() throws {
        let gif = try write(delays: [0.04, 0.04, 0.04], loopsForever: true)
        #expect(gif.frameCount == 3)
        #expect(gif.size == PixelSize(width: 8, height: 6))
    }

    @Test("each frame keeps its own delay, to the centisecond")
    func delays() throws {
        let gif = try write(delays: [0.03, 0.04, 0.10, 0.02], loopsForever: true)
        #expect(gif.delays.map { Int(($0 * 100).rounded()) } == [3, 4, 10, 2])
    }

    @Test("looping forever is written as loop count zero")
    func loopsForever() throws {
        #expect(try write(delays: [0.04, 0.04], loopsForever: true).loopCount == 0)
    }

    @Test("playing once writes no endless loop")
    func playsOnce() throws {
        #expect(try write(delays: [0.04, 0.04], loopsForever: false).loopCount != 0)
    }
}
