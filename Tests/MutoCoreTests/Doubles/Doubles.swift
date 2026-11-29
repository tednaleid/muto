// ABOUTME: Hand-written test doubles for the Core ports.
// ABOUTME: Each records what it was asked to do so a test can assert on it.

import Foundation
import MutoCore

/// Returns a one-pixel-value frame and records every request, apart from those made through a sequential reader.
final class RecordingRenderer: FrameRenderer, @unchecked Sendable {
    let info: SourceInfo
    private(set) var requests: [(time: Time, size: PixelSize)] = []
    /// The requests made through each sequential reader, in the order the readers were made.
    private(set) var readerRequests: [[(time: Time, size: PixelSize)]] = []
    /// The captions each drawn frame was given, and the frame's size.
    private(set) var drawn: [(texts: [String], size: PixelSize)] = []
    private var framesMade = 0
    /// A frame that captions were drawn on is filled with this.
    static let drawnValue: UInt8 = 200

    init(info: SourceInfo) {
        self.info = info
    }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        requests.append((sourceTime, size))
        return nextFrame(size: size)
    }

    func makeSequentialReader() -> any SequentialFrameReader {
        readerRequests.append([])
        return Reader(renderer: self, index: readerRequests.count - 1)
    }

    func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        drawn.append((captions.map(\.text), frame.size))
        return PixelBuffer(size: frame.size, bytes: Array(repeating: Self.drawnValue, count: frame.bytes.count))!
    }

    func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        frame
    }

    /// Each frame made is filled with its number, counting from 1.
    private func nextFrame(size: PixelSize) -> PixelBuffer {
        framesMade += 1
        return PixelBuffer(size: size, bytes: Array(repeating: UInt8(framesMade), count: size.pixelCount * 4))!
    }

    private struct Reader: SequentialFrameReader {
        let renderer: RecordingRenderer
        let index: Int

        func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
            renderer.readerRequests[index].append((sourceTime, size))
            return renderer.nextFrame(size: size)
        }
    }
}

final class RecordingEncoder: Encoder, @unchecked Sendable {
    private(set) var settings: [EncodeSettings] = []
    private(set) var outputs: [URL] = []
    private(set) var appended: [(firstByte: UInt8, delay: Time)] = []
    private(set) var finishCount = 0

    func makeSession(settings: EncodeSettings, output: URL) throws -> any EncodeSession {
        self.settings.append(settings)
        outputs.append(output)
        return Session(encoder: self)
    }

    struct Session: EncodeSession {
        let encoder: RecordingEncoder

        mutating func append(_ frame: PixelBuffer, delay: Time) throws {
            encoder.appended.append((frame.bytes[0], delay))
        }

        mutating func finish() throws {
            encoder.finishCount += 1
        }
    }
}
