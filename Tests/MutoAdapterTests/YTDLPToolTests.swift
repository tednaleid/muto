// ABOUTME: Tests for checking a downloaded release of yt-dlp against its published checksums.
// ABOUTME: They need no network: the list is in the form the project publishes.

import Foundation
@testable import MutoAdapters
import Testing

@Suite("yt-dlp's checksums")
struct YTDLPToolTests {
    @Test("a file's checksum is the one on its own line, and not that of a file whose name it begins")
    func list() {
        let list = "aa11  yt-dlp_macos\nbb22  yt-dlp_macos.zip\n"
        #expect(checksum(of: "yt-dlp_macos.zip", in: list) == "bb22")
        #expect(checksum(of: "yt-dlp_macos", in: list) == "aa11")
        #expect(checksum(of: "yt-dlp.exe", in: list) == nil)
        #expect(checksum(of: "yt-dlp_macos", in: "Not Found") == nil)
    }

    @Test("a file's own checksum is written as the list writes them")
    func file() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString)")
        try Data("abc".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try sha256(of: url) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
