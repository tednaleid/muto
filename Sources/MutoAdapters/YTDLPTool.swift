// ABOUTME: Muto's own copy of yt-dlp: downloaded when first needed, and replaced when it has grown old and there is a newer release.
// ABOUTME: Each release is kept unpacked in a folder named for it, since the form that comes as one file takes seconds to start.

import CryptoKit
import Foundation

struct YTDLPTool: Sendable {
    /// The folder that holds the release's folder.
    let folder: URL

    private static let releases = "https://github.com/yt-dlp/yt-dlp/releases"
    private static let prefix = "yt-dlp-"
    private static let archiveName = "yt-dlp_macos.zip"
    /// YouTube changes often enough that a copy this old may no longer work.
    private static let oldAfter: TimeInterval = 7 * 24 * 60 * 60

    /// The program, downloaded or replaced first when that is due. `downloading` is called before a download starts.
    func ready(downloading: @Sendable () -> Void) async throws -> URL {
        let files = FileManager.default
        let kept = releaseFolder()
        if let kept, let checked = try? files.attributesOfItem(atPath: kept.path)[.modificationDate] as? Date,
           Date().timeIntervalSince(checked) < Self.oldAfter {
            return program(in: kept)
        }
        do {
            let newest = try await newestRelease()
            if let kept, kept.lastPathComponent == Self.prefix + newest {
                // The folder's date says when it was last known to be the newest.
                try files.setAttributes([.modificationDate: Date()], ofItemAtPath: kept.path)
                return program(in: kept)
            }
            downloading()
            let fresh = try await download(newest)
            if let kept { try? files.removeItem(at: kept) }
            return program(in: fresh)
        } catch {
            // A download that is cancelled fails with an error of its own kind.
            try Task.checkCancellation()
            // A copy that cannot be replaced may still work, so the fetch goes on with it.
            guard let kept else { throw error }
            return program(in: kept)
        }
    }

    private func program(in release: URL) -> URL { release.appendingPathComponent("yt-dlp_macos") }

    private func releaseFolder() -> URL? {
        let names = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return names.filter { $0.lastPathComponent.hasPrefix(Self.prefix) && FileManager.default.isExecutableFile(atPath: program(in: $0).path) }
            .max { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// The name of the newest release, which is where the address of the latest one leads.
    private func newestRelease() async throws -> String {
        var request = URLRequest(url: try address("latest"))
        request.httpMethod = "HEAD"
        let (_, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let name = response.url?.lastPathComponent, name.first?.isNumber == true else {
            throw ToolError(description: "The newest release of yt-dlp, which fetches the video, could not be found")
        }
        return name
    }

    private func download(_ release: String) async throws -> URL {
        let files = FileManager.default
        let (archive, response) = try await URLSession.shared.download(from: try address("download/\(release)/\(Self.archiveName)"))
        defer { try? files.removeItem(at: archive) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw ToolError(description: "yt-dlp, which fetches the video, could not be downloaded")
        }
        let (sums, _) = try await URLSession.shared.data(from: try address("download/\(release)/SHA2-256SUMS"))
        guard let expected = checksum(of: Self.archiveName, in: String(bytes: sums, encoding: .utf8) ?? ""),
              try expected == sha256(of: archive) else {
            throw ToolError(description: "yt-dlp, which fetches the video, did not arrive as its makers published it, so it was not used. Try again.")
        }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        // Unpacked under another name and moved whole, so that a download that is stopped leaves no half of a program.
        let unpacked = folder.appendingPathComponent("unpacking-\(UUID().uuidString)")
        defer { try? files.removeItem(at: unpacked) }
        try await runTool(URL(fileURLWithPath: "/usr/bin/ditto"), ["-x", "-k", archive.path, unpacked.path], in: folder)
        let kept = folder.appendingPathComponent(Self.prefix + release)
        if !files.fileExists(atPath: kept.path) { try files.moveItem(at: unpacked, to: kept) }
        try files.setAttributes([.modificationDate: Date()], ofItemAtPath: kept.path)
        return kept
    }

    private func address(_ path: String) throws -> URL {
        guard let url = URL(string: "\(Self.releases)/\(path)") else { throw URLError(.badURL) }
        return url
    }
}

/// The checksum a release's list gives for one of its files: each line of the list is a checksum, two spaces and a file's name.
func checksum(of file: String, in list: String) -> String? {
    for line in list.split(whereSeparator: \.isNewline) {
        let words = line.split(separator: " ")
        if words.count == 2, words[1] == file { return String(words[0]) }
    }
    return nil
}

func sha256(of file: URL) throws -> String {
    SHA256.hash(data: try Data(contentsOf: file, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
}
