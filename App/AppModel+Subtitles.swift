// ABOUTME: Importing captions from an SRT subtitle file: one found beside the source, or one the user opened, dropped or chose.
// ABOUTME: Core reads the file's text and the editor adds the captions; this only finds the file and reports what happened.

import AppKit
import MutoCore
import UniformTypeIdentifiers

/// A subtitle file was opened with no source open, and the video it belongs to cannot be told.
struct NoVideoForSubtitles: Error, CustomStringConvertible {
    var subtitles: URL
    var candidates: Int
    var description: String {
        let name = subtitles.deletingPathExtension().lastPathComponent
        return candidates == 0
            ? "No video named \(name) is beside \(subtitles.lastPathComponent). Open a video first, then its subtitles."
            : "\(candidates) videos named \(name) are beside \(subtitles.lastPathComponent). Open one of them first, then its subtitles."
    }
}

extension AppModel {
    static let subtitleFileExtension = "srt"
    static var subtitleFileTypes: [UTType] { UTType(filenameExtension: subtitleFileExtension).map { [$0] } ?? [] }

    static func isSubtitles(_ url: URL) -> Bool { url.pathExtension.lowercased() == subtitleFileExtension }

    /// The videos and GIFs with the subtitle file's name in its folder.
    static func videos(beside subtitles: URL) -> [URL] {
        let name = subtitles.deletingPathExtension().lastPathComponent
        let files = (try? FileManager.default.contentsOfDirectory(at: subtitles.deletingLastPathComponent(), includingPropertiesForKeys: nil)) ?? []
        return files.filter { file in
            guard file.deletingPathExtension().lastPathComponent == name, let type = UTType(filenameExtension: file.pathExtension) else { return false }
            return type.conforms(to: .movie) || type.conforms(to: .gif)
        }
    }

    /// Imports a subtitle file the user opened: into the source that is open, or else into the one video with its name beside it,
    /// which is opened first. The user asked for these subtitles, so they are imported without a question.
    func openSubtitles(at url: URL) async throws {
        if !hasSource {
            let videos = Self.videos(beside: url)
            guard videos.count == 1 else { throw NoVideoForSubtitles(subtitles: url, candidates: videos.count) }
            try await open(videos[0])
            NSDocumentController.shared.noteNewRecentDocumentURL(videos[0])
            recentFiles = NSDocumentController.shared.recentDocumentURLs
        }
        subtitleOffer = nil
        importSubtitles(from: url)
    }

    /// The SRT file with the source's name in the source's folder, if there is one.
    static func subtitles(beside source: URL) -> URL? {
        let file = source.deletingPathExtension().appendingPathExtension(subtitleFileExtension)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// Adds the file's subtitles as captions, selected with the text tool so that their size and colour can be set together.
    func importSubtitles(from url: URL) {
        guard hasSource else { return }
        guard let data = try? Data(contentsOf: url) else {
            errorMessage = "Cannot read \(url.lastPathComponent)"
            return
        }
        let file = parseSRT(data)
        guard !file.captions.isEmpty else {
            errorMessage = "\(url.lastPathComponent) has no subtitles that can be read"
            return
        }
        setPlaying(false)
        tool = .text
        let before = captions.count
        perform(.importCaptions(file.captions))
        if captions.count == before {
            notice = Notice(kind: .warning, text: "No captions were added: the subtitles in \(url.lastPathComponent) are already captions")
        } else {
            notice = file.skipped == 0 ? nil : Notice(
                kind: .warning, text: "\(file.skipped) entries in \(url.lastPathComponent) could not be read and were left out"
            )
        }
    }

    func chooseSubtitles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.subtitleFileTypes
        panel.allowsMultipleSelection = false
        panel.directoryURL = source?.url.deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url {
            importSubtitles(from: url)
        }
    }

    /// Selects every caption with the text tool.
    func selectAllCaptions() {
        tool = .text
        perform(.selectAllCaptions)
    }
}
