// ABOUTME: Puts the encoded output on the clipboard and gives it to a drag out of the window.
// ABOUTME: Both use the bytes Export writes, and wait for them in the same way.

import AppKit
import MutoCore
import UniformTypeIdentifiers

struct ExportDestinationExists: Error, CustomStringConvertible {
    var path: String
    var description: String { "\(path) exists" }
}

extension AppModel {
    /// The output's size in bytes, as in "5.3 MB" or "\u{2248} 5.3 MB" for an estimate, followed by an ellipsis while a newer one is
    /// being worked out.
    var measureSummary: String {
        let measure = outputMeasure
        guard outputSize != nil, let bytes = measure.bytes else { return "" }
        return (measure.isExact ? "" : "\u{2248} ") + Int64(bytes).formatted(.byteCount(style: .file)) + (measure.isCurrent ? "" : "\u{2026}")
    }

    /// Where the file of the copied output is kept. It holds one file, that of the last copy.
    private static let copiedOutputFolder = FileManager.default.temporaryDirectory.appendingPathComponent("muto-copied")

    /// Puts the encoded output on the clipboard, as a GIF's bytes and as a file: an app that takes a pasted picture's
    /// bytes makes a still picture of them, where a pasted file stays the GIF it is.
    func copyOutput() {
        outputTask = Task {
            defer { outputTask = nil }
            do {
                guard let source, let data = try await outputData() else { return }
                let folder = Self.copiedOutputFolder
                try? FileManager.default.removeItem(at: folder)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let file = folder.appendingPathComponent(defaultOutputURL(forSource: source.url, fileExtension: "gif").lastPathComponent)
                try data.write(to: file)
                let item = NSPasteboardItem()
                item.setString(file.absoluteString, forType: .fileURL)
                item.setData(data, forType: NSPasteboard.PasteboardType(UTType.gif.identifier))
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.writeObjects([item])
                copiedOutputs += 1
            } catch is CancellationError {
                // The user stopped it, and knows.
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
                self.outputTask = Task {
                    defer { self.outputTask = nil }
                    do {
                        completion(try await self.outputData(), nil)
                    } catch {
                        completion(nil, error)
                    }
                }
            }
            return nil
        }
        return provider
    }
}
