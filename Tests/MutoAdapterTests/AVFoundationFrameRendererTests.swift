// ABOUTME: Contract tests for the AVFoundation frame renderer against a video written in code.
// ABOUTME: Covers source facts, choosing the frame for a source time, and scaling.

import AVFoundation
import Foundation
import MutoAdapters
import MutoCore
import Testing

private struct Color {
    var red: UInt8
    var green: UInt8
    var blue: UInt8
}

private let red = Color(red: 255, green: 0, blue: 0)
private let green = Color(red: 0, green: 255, blue: 0)
private let blue = Color(red: 0, green: 0, blue: 255)

private func solidPixelBuffer(_ color: Color, width: Int, height: Int) throws -> CVPixelBuffer {
    var created: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &created)
    let buffer = try #require(created)
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    let base = try #require(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
    let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
    for row in 0..<height {
        for column in 0..<width {
            let pixel = base + row * rowBytes + column * 4
            pixel[0] = color.blue
            pixel[1] = color.green
            pixel[2] = color.red
            pixel[3] = 255
        }
    }
    return buffer
}

/// Writes an H.264 video whose frames are solid colours, one tenth of a second each unless another length is given.
/// With `starts`, each frame begins at its own time in seconds, and the last one lasts a tenth of a second.
private func writeVideo(
    colors: [Color], width: Int = 64, height: Int = 48, frameDuration: CMTime = CMTime(value: 1, timescale: 10), starts: [Double]? = nil
) async throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).mp4")
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height
    ])
    // The track's own timescale, so that frame times are not rounded to the file's default one.
    input.mediaTimeScale = starts == nil ? frameDuration.timescale : 600
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    for (index, color) in colors.enumerated() {
        let buffer = try solidPixelBuffer(color, width: width, height: height)
        while !input.isReadyForMoreMediaData {
            try await Task.sleep(for: .milliseconds(5))
        }
        let time = starts.map { CMTime(seconds: $0[index], preferredTimescale: 600) } ?? CMTimeMultiply(frameDuration, multiplier: Int32(index))
        adaptor.append(buffer, withPresentationTime: time)
    }
    input.markAsFinished()
    let end = starts.map { CMTime(seconds: ($0.last ?? 0) + 0.1, preferredTimescale: 600) } ?? CMTimeMultiply(frameDuration, multiplier: Int32(colors.count))
    writer.endSession(atSourceTime: end)
    await writer.finishWriting()
    return url
}

/// The strongest channel of the buffer's centre pixel.
private func dominantChannel(_ buffer: PixelBuffer) -> String {
    let offset = ((buffer.size.height / 2) * buffer.size.width + buffer.size.width / 2) * 4
    let channels = [("red", buffer.bytes[offset]), ("green", buffer.bytes[offset + 1]), ("blue", buffer.bytes[offset + 2])]
    return channels.max { $0.1 < $1.1 }!.0
}

@Suite("AVFoundation frame renderer")
struct AVFoundationFrameRendererTests {
    private let fullSize = PixelSize(width: 64, height: 48)

    @Test("source facts come from the file")
    func sourceFacts() async throws {
        let url = try await writeVideo(colors: [red, green, blue, red, green])
        defer { try? FileManager.default.removeItem(at: url) }
        let info = try await AVFoundationFrameRenderer(url: url).info
        #expect(info.pixelSize == fullSize)
        #expect(abs(info.duration.seconds - 0.5) < 0.01)
        #expect(abs(info.nominalFrameRate - 10) < 0.01)
    }

    @Test("the frame rate is exact, so a frame's time worked out from it is that frame's time an hour into the source")
    func exactFrameRate() async throws {
        let url = try await writeVideo(colors: [red, green, blue, red, green, blue], frameDuration: CMTime(value: 1001, timescale: 30000))
        defer { try? FileManager.default.removeItem(at: url) }
        let rate = try await AVFoundationFrameRenderer(url: url).info.nominalFrameRate
        #expect(abs(rate - 30000.0 / 1001) < 0.000_000_001)
    }

    @Test("a source time selects the frame whose display interval contains it")
    func frameForTime() async throws {
        let url = try await writeVideo(colors: [red, green, blue])
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try await AVFoundationFrameRenderer(url: url)
        #expect(dominantChannel(try await renderer.frame(at: Time(seconds: 0), size: fullSize)) == "red")
        #expect(dominantChannel(try await renderer.frame(at: Time(seconds: 0.19), size: fullSize)) == "green")
        #expect(dominantChannel(try await renderer.frame(at: Time(seconds: 0.2), size: fullSize)) == "blue")
    }

    @Test("a time at the end of the source gives the last frame")
    func endOfSource() async throws {
        let url = try await writeVideo(colors: [red, green, blue])
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try await AVFoundationFrameRenderer(url: url)
        #expect(dominantChannel(try await renderer.frame(at: renderer.info.duration, size: fullSize)) == "blue")
    }

    @Test("the frame is scaled to the requested size")
    func scaled() async throws {
        let url = try await writeVideo(colors: [red])
        defer { try? FileManager.default.removeItem(at: url) }
        let frame = try await AVFoundationFrameRenderer(url: url).frame(at: .zero, size: PixelSize(width: 32, height: 24))
        #expect(frame.size == PixelSize(width: 32, height: 24))
        #expect(dominantChannel(frame) == "red")
    }

    @Test("a sequential reader gives the same frames as the renderer, going forward, across a jump, and back")
    func sequentialReader() async throws {
        let colors = [red, green, blue] + Array(repeating: red, count: 20) + [green, blue]
        let url = try await writeVideo(colors: colors)
        defer { try? FileManager.default.removeItem(at: url) }
        let reader = try await AVFoundationFrameRenderer(url: url).makeSequentialReader()
        func channel(_ seconds: Double) async throws -> String {
            dominantChannel(try await reader.frame(at: Time(seconds: seconds), size: fullSize))
        }
        #expect(try await channel(0) == "red")
        #expect(try await channel(0.19) == "green")
        #expect(try await channel(0.2) == "blue")
        #expect(try await channel(2.35) == "green")
        #expect(try await channel(2.5) == "blue")
        #expect(try await channel(0.1) == "green")
    }

    @Test("a sequential reader scales to the requested size, and its pixels are the renderer's")
    func sequentialReaderScales() async throws {
        let url = try await writeVideo(colors: [red, green])
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try await AVFoundationFrameRenderer(url: url)
        let size = PixelSize(width: 32, height: 24)
        let frame = try await renderer.makeSequentialReader().frame(at: Time(seconds: 0.1), size: size)
        #expect(frame.size == size)
        #expect(dominantChannel(frame) == "green")
        #expect(try await renderer.frame(at: Time(seconds: 0.1), size: size) == frame)
    }

    @Test("frames of unequal length are chosen by their own times, by the renderer and by a sequential reader alike")
    func unevenFrames() async throws {
        let url = try await writeVideo(colors: [red, green, blue, red], starts: [0, 0.1, 0.5, 0.55])
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try await AVFoundationFrameRenderer(url: url)
        let reader = renderer.makeSequentialReader()
        for (seconds, color) in [(0.05, "red"), (0.12, "green"), (0.3, "green"), (0.48, "green"), (0.51, "blue"), (0.56, "red")] {
            #expect(dominantChannel(try await renderer.frame(at: Time(seconds: seconds), size: fullSize)) == color, "renderer at \(seconds)")
            #expect(dominantChannel(try await reader.frame(at: Time(seconds: seconds), size: fullSize)) == color, "reader at \(seconds)")
        }
    }

    @Test("a file that is not a video is rejected in a sentence that names it, without the system's error codes")
    func notAVideo() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        try Data("not a video".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let error = try #require(await #expect(throws: SourceError.self) { _ = try await AVFoundationFrameRenderer(url: url) })
        #expect(error.description.hasPrefix("\(url.lastPathComponent) cannot be opened. "))
        #expect(!error.description.contains("Domain"))
        #expect(!error.description.contains("\n"))
    }
}
