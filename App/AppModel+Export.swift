// ABOUTME: Export: asks where the output goes and writes the encoded output there.
// ABOUTME: It writes the bytes the measure has made or is making, and encodes them itself only when there are none.

import AppKit
import MutoAdapters
import MutoCore
import MutoGIF

extension AppModel {
    func chooseExportDestination() {
        guard let source else { return }
        let suggestion = defaultOutputURL(forSource: source.url, fileExtension: "gif")
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.gif]
        panel.directoryURL = suggestion.deletingLastPathComponent()
        panel.nameFieldStringValue = suggestion.lastPathComponent
        // The output is encoded while the name is chosen.
        outputMeasure.requireEncoded(after: .zero)
        guard panel.runModal() == .OK, let url = panel.url else {
            // The GIF preview requires the encoded output for itself.
            if !wantsGIFPreview { outputMeasure.withdrawRequirement() }
            return
        }
        Task {
            do {
                try await export(to: url)
            } catch {
                errorMessage = "Export failed: \(Self.words(for: error))"
            }
        }
    }

    /// Writes the current edit to `url`, replacing any file there. The caller has confirmed the destination.
    func export(to url: URL) async throws {
        try await outputData()?.write(to: url, options: .atomic)
    }

    /// The encoded output of the current edit: the one already made or being made, or failing that one encoded here.
    func outputData() async throws -> Data? {
        // The edit as it is now is the one exported, whatever is changed while it encodes.
        guard let source, let plan = try plan() else { return nil }
        let quality = source.editor.project.quality
        exportAwaitsEncoding = true
        let encoded = await outputMeasure.encodedOutputWhenReady(of: source.editor.project)
        exportAwaitsEncoding = false
        if let encoded { return encoded }
        setPlaying(false)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-export-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }
        encodingExportProgress = 0
        defer { encodingExportProgress = nil }
        let renderer = source.renderer
        try await Task.detached {
            try await MutoCore.export(plan, quality: quality, renderer: renderer, encoder: WholeFileEncoder(MutoGIFEncoder()), to: url) { done, total in
                // A report can arrive after the export has ended; it must not bring the progress bar back.
                Task { @MainActor in
                    if self.encodingExportProgress != nil { self.encodingExportProgress = Double(done) / Double(total) }
                }
            }
        }.value
        return try Data(contentsOf: url)
    }

    func export(toPath path: String, overwrite: Bool) async throws {
        if FileManager.default.fileExists(atPath: path), !overwrite {
            throw ExportDestinationExists(path: path)
        }
        try await export(to: URL(fileURLWithPath: path))
    }
}
