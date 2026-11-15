// ABOUTME: Hand-written test doubles for the Core ports.
// ABOUTME: Each records what it was asked to do so a test can assert on it.

import Foundation
import MutoCore

/// Returns a one-pixel-value frame and records every request.
final class RecordingRenderer: FrameRenderer, @unchecked Sendable {
    let info: SourceInfo
    private(set) var requests: [(time: Time, size: PixelSize)] = []

    init(info: SourceInfo) {
        self.info = info
    }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        requests.append((sourceTime, size))
        return PixelBuffer(size: size, bytes: Array(repeating: UInt8(requests.count), count: size.pixelCount * 4))!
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
