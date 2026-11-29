// ABOUTME: Importing captions from an SRT subtitle file: one found beside the source, or one chosen from the File menu.
// ABOUTME: Core reads the file's text and the editor adds the captions; this only finds the file and reports what happened.

import AppKit
import MutoCore
import UniformTypeIdentifiers

extension AppModel {
    /// The SRT file with the source's name in the source's folder, if there is one.
    static func subtitles(beside source: URL) -> URL? {
        let file = source.deletingPathExtension().appendingPathExtension("srt")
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
        perform(.importCaptions(file.captions))
        notice = file.skipped == 0 ? nil : Notice(
            kind: .warning, text: "\(file.skipped) entries in \(url.lastPathComponent) could not be read and were left out"
        )
    }

    func chooseSubtitles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = UTType(filenameExtension: "srt").map { [$0] } ?? []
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
