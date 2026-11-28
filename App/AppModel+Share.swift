// ABOUTME: Puts the encoded output on the clipboard and gives it to a drag out of the window.
// ABOUTME: Both use the bytes Export writes, and wait for them in the same way.

import AppKit
import MutoCore
import UniformTypeIdentifiers

extension AppModel {
    /// The output's size in bytes, as in "5.3 MB" or "\u{2248} 5.3 MB" for an estimate, followed by an ellipsis while a newer one is
    /// being worked out.
    var measureSummary: String {
        let measure = outputMeasure
        guard outputSize != nil, let bytes = measure.bytes else { return "" }
        return (measure.isExact ? "" : "\u{2248} ") + Int64(bytes).formatted(.byteCount(style: .file)) + (measure.isCurrent ? "" : "\u{2026}")
    }

    /// Puts the encoded output on the clipboard as a GIF.
    func copyOutput() {
        Task {
            do {
                guard let data = try await outputData() else { return }
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setData(data, forType: NSPasteboard.PasteboardType(UTType.gif.identifier))
                copiedOutputs += 1
            } catch {
                errorMessage = "Copy failed: \(Self.words(for: error))"
            }
        }
    }

    /// The encoded output for a drag. It is asked for when the drag is dropped, and named as Export would name it.
    func outputItemProvider() -> NSItemProvider {
        let provider = NSItemProvider()
        if let url = source?.url {
            provider.suggestedName = defaultOutputURL(forSource: url, fileExtension: "gif").deletingPathExtension().lastPathComponent
        }
        provider.registerDataRepresentation(forTypeIdentifier: UTType.gif.identifier, visibility: .all) { completion in
            Task { @MainActor in
                do {
                    completion(try await self.outputData(), nil)
                } catch {
                    completion(nil, error)
                }
            }
            return nil
        }
        return provider
    }
}
