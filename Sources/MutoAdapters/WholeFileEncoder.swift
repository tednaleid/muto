// ABOUTME: Wraps an encoder so its output location only ever holds a whole file.
// ABOUTME: The wrapped encoder writes beside the output, and the result is moved into place when the session finishes.

import Foundation
import MutoCore

public struct WholeFileEncoder: Encoder {
    private let encoder: any Encoder

    public init(_ encoder: any Encoder) {
        self.encoder = encoder
    }

    public func makeSession(settings: EncodeSettings, output: URL) throws -> any EncodeSession {
        // Beside the output, so the move at the end stays on one volume. The leading dot hides it in Finder.
        let partial = output.deletingLastPathComponent()
            .appendingPathComponent(".\(output.lastPathComponent).\(UUID().uuidString).partial")
        return Session(session: try encoder.makeSession(settings: settings, output: partial), partial: partial, output: output)
    }

    /// A class, so that a session dropped before it finishes can remove what it wrote.
    private final class Session: EncodeSession {
        private var session: any EncodeSession
        private let partial: URL
        private let output: URL
        private var isFinished = false

        init(session: any EncodeSession, partial: URL, output: URL) {
            self.session = session
            self.partial = partial
            self.output = output
        }

        deinit {
            if !isFinished { try? FileManager.default.removeItem(at: partial) }
        }

        func append(_ frame: PixelBuffer, delay: Time) throws {
            try session.append(frame, delay: delay)
        }

        var bytesWritten: Int { session.bytesWritten }

        func finish() throws {
            try session.finish()
            if FileManager.default.fileExists(atPath: output.path) {
                _ = try FileManager.default.replaceItemAt(output, withItemAt: partial)
            } else {
                try FileManager.default.moveItem(at: partial, to: output)
            }
            isFinished = true
        }
    }
}
