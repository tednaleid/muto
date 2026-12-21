// ABOUTME: The edit as a document: its name in the title bar, whether it has changes that are kept nowhere,
// ABOUTME: the question asked before those are lost, and the files opened lately.

import AppKit
import MutoCore

extension AppModel {
    /// What went wrong last, when the notice is of that kind. Setting it shows an error, and nil takes any notice away.
    var errorMessage: String? {
        get { notice?.kind == .error ? notice?.text : nil }
        set { notice = newValue.map { Notice(kind: .error, text: $0) } }
    }

    /// The file the window is of: the project file when the edit has one, and otherwise the source.
    var documentFile: URL? { projectFile ?? source?.url }

    var windowTitle: String { documentFile?.lastPathComponent ?? "Muto" }

    /// Whether the edit has changes that are in no project file and no exported output.
    var hasUnsavedEdits: Bool { project != nil && project != keptProject }

    /// Whether what is open may be closed: at once when nothing would be lost, and otherwise as the user answers.
    func mayDiscardEdit() -> Bool {
        guard hasUnsavedEdits else { return true }
        let alert = NSAlert()
        alert.messageText = "Do you want to save the changes to \(windowTitle)?"
        alert.informativeText = "The edit is in no project file and no exported GIF. Your changes will be lost if you don't save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Don't Save")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            saveProject()
            // A save panel that was canceled, or a save that failed, leaves the changes unsaved.
            return !hasUnsavedEdits
        case .alertSecondButtonReturn:
            return true
        default:
            return false
        }
    }

    /// Lets the edit's changes go, so that closing is not asked about twice.
    func discardEdit() {
        keptProject = project
    }

    /// Whether nothing is open in the window and nothing is being opened, so that a file may open here.
    var isEmpty: Bool { source == nil && opening == nil }

    /// Whether `url` is the file open in the window, or the one being opened. A link's video is only held while its file is there.
    func holds(_ url: URL) -> Bool {
        guard url.isFileURL else {
            guard let id = youTubeVideoID(in: url.absoluteString) else { return false }
            if let opening, !opening.isFileURL { return youTubeVideoID(in: opening.absoluteString) == id }
            return [source?.url, opening].compactMap { $0 }
                .contains { isFetchedVideo($0, id: id, upTo: Preferences.fetchSize) && FileManager.default.fileExists(atPath: $0.path) }
        }
        return [projectFile, source?.url, opening].compactMap { $0 }
            .contains { $0.isFileURL && $0.standardizedFileURL.path == url.standardizedFileURL.path }
    }

    func chooseSource() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .gif] + Self.projectFileTypes + Self.subtitleFileTypes
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            openChosen(url)
        }
    }

    /// Opens a file the user chose, in the window the app's list of windows says: an edit that is open stays in its window.
    func openChosen(_ url: URL) {
        windows?.open(url, from: self)
    }
}

/// Opens the files Finder and the Dock send, and asks about unsaved changes before the app quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The app's list of windows, which the app sets as it starts.
    @MainActor static var windows: Windows?

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { Self.windows?.open(url) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Self.windows?.mayQuit() == false ? .terminateCancel : .terminateNow
    }
}
