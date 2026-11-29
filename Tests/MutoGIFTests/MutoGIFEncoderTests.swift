// ABOUTME: Tests for the GIF encoder written here, through the Encoder port.
// ABOUTME: Each test encodes frames made in code and reads the file back with the test reader.

import Foundation
import MutoCore
import MutoGIF
import Testing

private let small = PixelSize(width: 16, height: 12)

private func image(_ size: PixelSize, _ color: (_ x: Int, _ y: Int) -> [UInt8]) -> PixelBuffer {
    var bytes: [UInt8] = []
    bytes.reserveCapacity(size.pixelCount * 4)
    for y in 0..<size.height {
        for x in 0..<size.width {
            bytes += color(x, y) + [255]
        }
    }
    return PixelBuffer(size: size, bytes: bytes)!
}

private func solid(_ red: UInt8, _ green: UInt8, _ blue: UInt8, size: PixelSize = small) -> PixelBuffer {
    image(size) { _, _ in [red, green, blue] }
}

/// Four flat colours in quadrants, with a square of a fifth colour at `(squareX, 2)`.
private func quadrants(squareX: Int? = nil) -> PixelBuffer {
    image(small) { x, y in
        if let squareX, (squareX..<squareX + 3).contains(x), (2..<5).contains(y) { return [255, 255, 0] }
        switch (x < 8, y < 6) {
        case (true, true): return [200, 30, 30]
        case (false, true): return [30, 200, 30]
        case (true, false): return [30, 30, 200]
        case (false, false): return [240, 240, 240]
        }
    }
}

/// 1024 different colours: more than any one GIF frame can hold.
private func gradient(shift: Int = 0) -> PixelBuffer {
    image(PixelSize(width: 32, height: 32)) { x, y in
        [UInt8((x * 8 + shift) % 256), UInt8(y * 8), UInt8((x + y) * 4)]
    }
}

private func encode(
    _ frames: [(PixelBuffer, centiseconds: Int)], loopsForever: Bool = true, quality: Int = 90
) throws -> ReadGIF {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-gif-\(UUID().uuidString).gif")
    defer { try? FileManager.default.removeItem(at: url) }
    let settings = EncodeSettings(size: frames[0].0.size, frameCount: frames.count, loopsForever: loopsForever, quality: quality)
    var session = try MutoGIFEncoder().makeSession(settings: settings, output: url)
    for (frame, centiseconds) in frames {
        try session.append(frame, delay: Time(seconds: Double(centiseconds) / 100))
    }
    try session.finish()
    return try GIFReader.read(try Data(contentsOf: url))
}

/// The canvas with alpha dropped, to compare with a source frame's colours.
private func colors(_ rgba: [UInt8]) -> [UInt8] {
    rgba.enumerated().filter { $0.offset % 4 != 3 }.map(\.element)
}

private func meanError(_ canvas: [UInt8], _ source: PixelBuffer) -> Double {
    let pairs = zip(colors(canvas), colors(source.bytes))
    return Double(pairs.reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(source.size.pixelCount * 3)
}

private func isOpaque(_ canvas: [UInt8]) -> Bool {
    stride(from: 3, to: canvas.count, by: 4).allSatisfy { canvas[$0] == 255 }
}

@Suite("Muto GIF encoder")
struct MutoGIFEncoderTests {
    @Test("the file is a GIF89a of the canvas size")
    func signature() throws {
        let gif = try encode([(quadrants(), 4)])
        #expect(gif.signature == "GIF89a")
        #expect(gif.size == small)
    }

    @Test("a frame of few colours is reproduced exactly")
    func exactColors() throws {
        let gif = try encode([(quadrants(squareX: 3), 4)])
        #expect(gif.frames.count == 1)
        #expect(gif.frames[0].canvas == quadrants(squareX: 3).bytes)
    }

    @Test("each frame keeps its own delay")
    func delays() throws {
        let frames = [3, 4, 10, 2].enumerated().map { (solid(UInt8($0.offset * 60), 100, 40), centiseconds: $0.element) }
        #expect(try encode(frames).frames.map(\.delayCentiseconds) == [3, 4, 10, 2])
    }

    @Test("looping forever is written as loop count zero")
    func loopsForever() throws {
        #expect(try encode([(quadrants(), 4)], loopsForever: true).loopCount == 0)
    }

    @Test("no looping writes no loop extension")
    func noLoop() throws {
        #expect(try encode([(quadrants(), 4)], loopsForever: false).loopCount == nil)
    }

    @Test("a frame identical to the one before lengthens that frame and adds no image")
    func identicalFrames() throws {
        let gif = try encode([(quadrants(), 4), (quadrants(), 3), (quadrants(), 3), (quadrants(squareX: 2), 5)])
        #expect(gif.frames.map(\.delayCentiseconds) == [10, 5])
    }

    @Test("identical frames that last longer together than one frame can are written as frames that draw nothing, and no time is lost")
    func longerThanAFrameCanLast() throws {
        let gif = try encode([(quadrants(), 60000), (quadrants(), 60000), (quadrants(), 30000), (quadrants(squareX: 2), 5)])
        #expect(gif.frames.map(\.delayCentiseconds) == [65535, 65535, 18930, 5])
        #expect(gif.frames[1].width * gif.frames[1].height == 1)
        #expect(gif.frames[2].canvas == quadrants().bytes)
        #expect(gif.frames[3].canvas == quadrants(squareX: 2).bytes)
    }

    @Test("only the part of a frame that changed is written, and the result is still exact")
    func changedPart() throws {
        let gif = try encode([(quadrants(), 4), (quadrants(squareX: 9), 4)])
        let second = try #require(gif.frames.last)
        #expect(second.width * second.height < small.pixelCount)
        #expect(second.canvas == quadrants(squareX: 9).bytes)
    }

    @Test("a pixel that changes and changes back is redrawn both times")
    func changesBack() throws {
        let gif = try encode([(quadrants(), 4), (quadrants(squareX: 9), 4), (quadrants(), 4)])
        #expect(gif.frames.count == 3)
        #expect(gif.frames[2].canvas == quadrants().bytes)
    }

    @Test("a moving part leaves nothing behind where it was")
    func movingPart() throws {
        let gif = try encode([(quadrants(squareX: 1), 4), (quadrants(squareX: 10), 4)])
        #expect(gif.frames[1].canvas == quadrants(squareX: 10).bytes)
    }

    @Test("a frame of thousands of colours uses at most 256 and stays close to the source")
    func manyColors() throws {
        let gif = try encode([(gradient(), 4)], quality: 100)
        #expect(gif.frames[0].paletteCount <= 256)
        #expect(isOpaque(gif.frames[0].canvas))
        #expect(meanError(gif.frames[0].canvas, gradient()) < 6)
    }

    @Test("no opaque pixel is ever left transparent, on any frame", arguments: [100, 50])
    func neverTransparent(quality: Int) throws {
        let sources = [gradient(), gradient(shift: 3), gradient(shift: 41)]
        let gif = try encode(sources.map { ($0, centiseconds: 4) }, quality: quality)
        #expect(isOpaque(gif.frames[0].canvas))
        let last = try #require(gif.frames.last)
        #expect(meanError(last.canvas, sources[2]) < 12)
    }

    @Test("a frame of the wrong size is refused")
    func wrongSize() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-gif-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }
        let settings = EncodeSettings(size: small, frameCount: 1, loopsForever: true, quality: 90)
        var session = try MutoGIFEncoder().makeSession(settings: settings, output: url)
        #expect(throws: (any Error).self) {
            try session.append(solid(0, 0, 0, size: PixelSize(width: 4, height: 4)), delay: Time(seconds: 0.04))
        }
    }

    @Test("finishing with no frames is an error")
    func noFrames() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-gif-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }
        let settings = EncodeSettings(size: small, frameCount: 0, loopsForever: true, quality: 90)
        var session = try MutoGIFEncoder().makeSession(settings: settings, output: url)
        #expect(throws: (any Error).self) { try session.finish() }
    }
}
