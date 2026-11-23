// ABOUTME: Contract tests for the whole-file encoder: what is on disk before, after and without a finish.
// ABOUTME: Each assertion looks at real files in a directory, which no fake could answer.

import Foundation
import MutoAdapters
import MutoCore
import Testing

/// Writes a line to its output for every frame, as a real encoder writes a growing file.
private struct LineEncoder: Encoder {
    struct Session: EncodeSession {
        var output: URL
        var lines = ""

        mutating func append(_ frame: PixelBuffer, delay: Time) throws {
            lines += "frame\n"
            try Data(lines.utf8).write(to: output)
        }

        mutating func finish() throws {}

        var bytesWritten: Int { lines.utf8.count }
    }

    func makeSession(settings: EncodeSettings, output: URL) throws -> any EncodeSession {
        Session(output: output)
    }
}

@Suite("Whole-file encoder")
struct WholeFileEncoderTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString)")
    private var output: URL { directory.appendingPathComponent("out.gif") }
    private let frame = PixelBuffer(size: PixelSize(width: 1, height: 1), bytes: [0, 0, 0, 255])!

    private func makeSession() throws -> any EncodeSession {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let settings = EncodeSettings(size: frame.size, frameCount: 2, loopsForever: true, quality: 90)
        return try WholeFileEncoder(LineEncoder()).makeSession(settings: settings, output: output)
    }

    private func contents() -> String? {
        try? String(contentsOf: output, encoding: .utf8)
    }

    private func fileNames() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    }

    @Test("the bytes written are those of the wrapped session")
    func bytesWritten() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        var session = try makeSession()
        try session.append(frame, delay: Time(seconds: 0.1))
        #expect(session.bytesWritten == 6)
        try session.append(frame, delay: Time(seconds: 0.1))
        #expect(session.bytesWritten == 12)
    }

    @Test("the output appears only when the session finishes, and nothing else is left beside it")
    func appearsOnFinish() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        var session = try makeSession()
        try session.append(frame, delay: Time(seconds: 0.1))
        #expect(contents() == nil)
        try session.append(frame, delay: Time(seconds: 0.1))
        try session.finish()
        #expect(contents() == "frame\nframe\n")
        #expect(fileNames() == ["out.gif"])
    }

    @Test("a file already at the output stays whole until the session finishes, then is replaced")
    func replacesOnFinish() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        var session = try makeSession()
        try Data("earlier".utf8).write(to: output)
        try session.append(frame, delay: Time(seconds: 0.1))
        #expect(contents() == "earlier")
        try session.finish()
        #expect(contents() == "frame\n")
        #expect(fileNames() == ["out.gif"])
    }

    @Test("a session dropped before it finishes leaves no file of its own and does not touch the output")
    func abandoned() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        do {
            var session = try makeSession()
            try Data("earlier".utf8).write(to: output)
            try session.append(frame, delay: Time(seconds: 0.1))
        }
        #expect(contents() == "earlier")
        #expect(fileNames() == ["out.gif"])
    }
}
