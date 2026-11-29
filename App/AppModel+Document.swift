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

    /// Whether what is open may be replaced or closed: at once when nothing would be lost, and otherwise as the user answers.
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
            // A save panel that was cancelled, or a save that failed, leaves the changes unsaved.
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

    /// Opens a file the user chose, after asking about changes that opening it would lose.
    func openChosen(_ url: URL) {
        // Subtitles are added to the edit that is open, so nothing is lost by opening them.
        guard !Self.isSubtitles(url) else { return openReportingErrors(url) }
        guard mayDiscardEdit() else { return }
        NSDocumentController.shared.noteNewRecentDocumentURL(url)
        recentFiles = NSDocumentController.shared.recentDocumentURLs
        openReportingErrors(url)
    }

    func clearRecentFiles() {
        NSDocumentController.shared.clearRecentDocuments(nil)
        recentFiles = []
    }
}

/// Asks about unsaved changes before the app quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model?.mayDiscardEdit() == false ? .terminateCancel : .terminateNow
    }
}
