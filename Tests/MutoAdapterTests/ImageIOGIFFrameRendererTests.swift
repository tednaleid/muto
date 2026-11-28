// ABOUTME: Contract tests for the ImageIO GIF frame renderer against GIFs written in code.
// ABOUTME: Covers frame delays, choosing and composing the frame for a source time, and scaling.

import Foundation
import MutoAdapters
import MutoCore
import MutoGIF
import Testing

private let size = PixelSize(width: 64, height: 48)

private struct Color {
    var red: UInt8
    var green: UInt8
    var blue: UInt8
}

private let red = Color(red: 255, green: 0, blue: 0)
private let green = Color(red: 0, green: 255, blue: 0)
private let blue = Color(red: 0, green: 0, blue: 255)

/// A frame of `background` with an 8 by 8 square of `square` at its centre.
private func frame(_ background: Color, square: Color? = nil) -> PixelBuffer {
    var bytes: [UInt8] = []
    for row in 0..<size.height {
        for column in 0..<size.width {
            let inSquare = abs(row - size.height / 2) < 4 && abs(column - size.width / 2) < 4
            let color = inSquare ? (square ?? background) : background
            bytes += [color.red, color.green, color.blue, 255]
        }
    }
    return PixelBuffer(size: size, bytes: bytes)!
}

private func writeGIF(_ frames: [PixelBuffer], delays: [Double]) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).gif")
    let settings = EncodeSettings(size: size, frameCount: frames.count, loopsForever: true, quality: 100)
    var session = try MutoGIFEncoder().makeSession(settings: settings, output: url)
    for (frame, delay) in zip(frames, delays) {
        try session.append(frame, delay: Time(seconds: delay))
    }
    try session.finish()
    return url
}

/// The strongest channel of the pixel at a position.
private func dominantChannel(_ buffer: PixelBuffer, row: Int? = nil, column: Int? = nil) -> String {
    let offset = ((row ?? buffer.size.height / 2) * buffer.size.width + (column ?? buffer.size.width / 2)) * 4
    let channels = [("red", buffer.bytes[offset]), ("green", buffer.bytes[offset + 1]), ("blue", buffer.bytes[offset + 2])]
    return channels.max { $0.1 < $1.1 }!.0
}

@Suite("ImageIO GIF frame renderer")
struct ImageIOGIFFrameRendererTests {
    @Test("a GIF held in memory is read as the same GIF in a file is")
    func fromData() async throws {
        let url = try writeGIF([frame(red), frame(green), frame(blue)], delays: [0.1, 0.05, 0.2])
        defer { try? FileManager.default.removeItem(at: url) }
        let inFile = try ImageIOGIFFrameRenderer(url: url)
        let inMemory = try ImageIOGIFFrameRenderer(data: Data(contentsOf: url))
        #expect(inMemory.info == inFile.info)
        #expect(dominantChannel(try await inMemory.frame(at: Time(seconds: 0.12), size: size)) == "green")
        let reader = inMemory.makeSequentialReader()
        #expect(dominantChannel(try await reader.frame(at: Time(seconds: 0.2), size: size)) == "blue")
        #expect(throws: SourceError.self) { _ = try ImageIOGIFFrameRenderer(data: Data("not a GIF".utf8)) }
    }

    @Test("source facts come from the file, with each frame's own delay")
    func sourceFacts() throws {
        let url = try writeGIF([frame(red), frame(green), frame(blue)], delays: [0.1, 0.05, 0.2])
        defer { try? FileManager.default.removeItem(at: url) }
        let info = try ImageIOGIFFrameRenderer(url: url).info
        #expect(info.pixelSize == size)
        #expect(info.frameDurations?.map { ($0.seconds * 100).rounded() } == [10, 5, 20])
        #expect(abs(info.duration.seconds - 0.35) < 1e-6)
        #expect(abs(info.nominalFrameRate - 3 / 0.35) < 1e-6)
    }

    @Test("a source time selects the frame whose display interval contains it")
    func frameForTime() async throws {
        let url = try writeGIF([frame(red), frame(green), frame(blue)], delays: [0.1, 0.05, 0.2])
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try ImageIOGIFFrameRenderer(url: url)
        #expect(dominantChannel(try await renderer.frame(at: .zero, size: size)) == "red")
        #expect(dominantChannel(try await renderer.frame(at: Time(seconds: 0.1), size: size)) == "green")
        #expect(dominantChannel(try await renderer.frame(at: Time(seconds: 0.149), size: size)) == "green")
        #expect(dominantChannel(try await renderer.frame(at: Time(seconds: 0.15), size: size)) == "blue")
        #expect(dominantChannel(try await renderer.frame(at: renderer.info.duration, size: size)) == "blue")
    }

    @Test("a frame stored as only its changed part is returned whole, in any order of asking")
    func composed() async throws {
        let url = try writeGIF([frame(red), frame(red, square: green), frame(red, square: blue)], delays: [0.1, 0.1, 0.1])
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try ImageIOGIFFrameRenderer(url: url)
        let last = try await renderer.frame(at: Time(seconds: 0.25), size: size)
        #expect(dominantChannel(last) == "blue")
        #expect(dominantChannel(last, row: 2, column: 2) == "red")
        let middle = try await renderer.frame(at: Time(seconds: 0.15), size: size)
        #expect(dominantChannel(middle) == "green")
        #expect(dominantChannel(middle, row: 2, column: 2) == "red")
    }

    @Test("readers of frames in order give the renderer's frames, whatever is asked of the renderer or of another reader between")
    func sequentialReaders() async throws {
        let url = try writeGIF([frame(red), frame(red, square: green), frame(red, square: blue)], delays: [0.1, 0.1, 0.1])
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try ImageIOGIFFrameRenderer(url: url)
        let first = renderer.makeSequentialReader()
        let second = renderer.makeSequentialReader()
        #expect(dominantChannel(try await first.frame(at: .zero, size: size)) == "red")
        #expect(dominantChannel(try await second.frame(at: Time(seconds: 0.25), size: size)) == "blue")
        #expect(dominantChannel(try await first.frame(at: Time(seconds: 0.15), size: size)) == "green")
        #expect(dominantChannel(try await renderer.frame(at: .zero, size: size)) == "red")
        #expect(dominantChannel(try await first.frame(at: Time(seconds: 0.25), size: size)) == "blue")
        #expect(dominantChannel(try await second.frame(at: Time(seconds: 0.15), size: size)) == "green")
    }

    @Test("the frame is scaled to the requested size")
    func scaled() async throws {
        let url = try writeGIF([frame(green)], delays: [0.1])
        defer { try? FileManager.default.removeItem(at: url) }
        let scaled = try await ImageIOGIFFrameRenderer(url: url).frame(at: .zero, size: PixelSize(width: 32, height: 24))
        #expect(scaled.size == PixelSize(width: 32, height: 24))
        #expect(dominantChannel(scaled) == "green")
    }

    @Test("a delay of 0 or 1 centisecond counts as 10, as browsers show it")
    func shortDelays() throws {
        let url = try writeGIF([frame(red), frame(green), frame(blue)], delays: [0, 0.01, 0.02])
        defer { try? FileManager.default.removeItem(at: url) }
        let info = try ImageIOGIFFrameRenderer(url: url).info
        #expect(info.frameDurations?.map { ($0.seconds * 100).rounded() } == [10, 10, 2])
    }

    @Test("a file that is not a GIF is rejected")
    func notAGIF() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).gif")
        try Data("not a gif".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: (any Error).self) { _ = try ImageIOGIFFrameRenderer(url: url) }
    }

    @Test("opening a source by its contents gives a GIF its frame delays")
    func openedByContents() async throws {
        let url = try writeGIF([frame(red), frame(green)], delays: [0.1, 0.1])
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try await openSource(at: url).info.frameDurations?.count == 2)
    }
}
