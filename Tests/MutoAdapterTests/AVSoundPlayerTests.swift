// ABOUTME: Contract tests for opening a file's sound: a file with sound gives a player, and one without gives none.
// ABOUTME: The files are written in code.

import AVFoundation
import Foundation
import MutoAdapters
import MutoCore
import Testing

/// Writes one second of silence as a WAV file.
private func writeSound() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).wav")
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8000))
    buffer.frameLength = 8000
    try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
    return url
}

@Suite("AVSoundPlayer")
@MainActor
struct AVSoundPlayerTests {
    @Test("a file with sound gives a player, which is silent until it is played")
    func sound() async throws {
        let url = try writeSound()
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try #require(await openSound(at: url))
        #expect(player.heard == .silent)
        player.play(from: Time(seconds: 0.2), rate: 1)
        #expect(player.heard == .starting)
        player.stop()
        #expect(player.heard == .silent)
    }

    @Test("a file with no sound gives no player")
    func noSound() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).gif")
        try Data("GIF89a".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(await openSound(at: url) == nil)
    }
}
