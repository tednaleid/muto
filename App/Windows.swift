// ABOUTME: The edit windows that are open, each with a model of its own, and which of them is in front.
// ABOUTME: It decides which window a file opens in: the one that has it, one with nothing open, or a window made for it.

import AppKit
import MutoAdapters
import MutoCore
import Observation

@MainActor
@Observable
final class Windows {
    /// The models of the open edit windows, in the order they were opened.
    private(set) var models: [AppModel] = []
    /// The model of the edit window that is in front of the others, or was last.
    private(set) var front: AppModel?
    /// Files that wait for a window to be made for them.
    private var waiting: [URL] = []
    /// Makes another edit window. The app sets it as it starts.
    @ObservationIgnored private var openWindow: (() -> Void)?
    /// What the menus read while no edit window is open. Nothing is ever opened in it.
    let none = AppModel()

    /// The front window's model, for the menus and the dev server.
    var current: AppModel { front ?? none }

    init() {
        none.windows = self
    }

    /// Takes up the way to make an edit window, and makes one for each file that was sent before there was a way.
    func canOpenWindows(_ open: @escaping () -> Void) {
        let isFirst = openWindow == nil
        openWindow = open
        if isFirst { for _ in waiting { open() } }
    }

    /// Takes up the model of a window that has come on screen, and gives it a file that waits for a window.
    func add(_ model: AppModel, in window: NSWindow) {
        model.window = window
        model.windows = self
        window.isDocumentEdited = model.hasUnsavedEdits
        guard !models.contains(where: { $0 === model }) else { return }
        models.append(model)
        front = model
        if !waiting.isEmpty { model.openReportingErrors(waiting.removeFirst()) }
    }

    func cameToFront(_ model: AppModel) {
        if models.contains(where: { $0 === model }) { front = model }
    }

    /// Lets go of a closed window's model, and stops what it was playing or encoding.
    func closed(_ model: AppModel) {
        model.setPlaying(false)
        model.outputTask?.cancel()
        models.removeAll { $0 === model }
        // The window that takes its place in front may have said so already, or may say so next.
        if front === model { front = models.first { $0.window?.isMainWindow == true } ?? models.last }
    }

    /// Opens a file the user chose. A window that has the file comes to the front. Otherwise it opens in a window with nothing open,
    /// the asking window first, or in a window made for it. Subtitles are added to the edit in the asking window, or the front one.
    func open(_ url: URL, from asker: AppModel? = nil) {
        let asker = asker.flatMap { asker in models.contains { $0 === asker } ? asker : nil }
        if AppModel.isSubtitles(url), let target = asker ?? front {
            target.openReportingErrors(url)
            return
        }
        if url.isFileURL, !AppModel.isSubtitles(url) {
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            refreshRecentFiles()
        }
        if let holder = models.first(where: { $0.holds(url) }) {
            bringForward(holder)
        } else if let empty = ([asker, front].compactMap { $0 } + models).first(where: { $0.isEmpty }) {
            empty.openReportingErrors(url)
            bringForward(empty)
        } else {
            waiting.append(url)
            openWindow?()
        }
    }

    /// A window of an app that is not active does not say that it came to the front, so it is taken as the front one here.
    private func bringForward(_ model: AppModel) {
        model.window?.makeKeyAndOrderFront(nil)
        front = model
    }

    func chooseSource() {
        current.chooseSource()
    }

    /// Asks for a link to a YouTube video, offering one that has been copied, and opens the video.
    func chooseLink() {
        let alert = NSAlert()
        alert.messageText = "Open a YouTube video"
        alert.informativeText = "Paste a link to the video, or its id. The video is fetched into \(defaultFetchFolder().path) and opened."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
        field.placeholderString = "https://www.youtube.com/watch?v=\u{2026}"
        if let copied = NSPasteboard.general.string(forType: .string), youTubeVideoID(in: copied) != nil {
            field.stringValue = copied.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        alert.accessoryView = field
        alert.addButton(withTitle: "Open")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        openLink(field.stringValue)
    }

    /// Opens the YouTube video that `text` names, in a window with nothing open or one made for it.
    func openLink(_ text: String) {
        guard let link = youTubeVideoID(in: text).flatMap(youTubeLink(toVideo:)) else {
            current.errorMessage = "\(NotAVideoLink(text: text))"
            return
        }
        open(link)
    }

    func clearRecentFiles() {
        NSDocumentController.shared.clearRecentDocuments(nil)
        refreshRecentFiles()
    }

    private func refreshRecentFiles() {
        let recent = NSDocumentController.shared.recentDocumentURLs
        for model in models + [none] { model.recentFiles = recent }
    }

    /// Whether the app may quit: each window with changes kept nowhere is brought forward and asked about.
    func mayQuit() -> Bool {
        for model in models where model.hasUnsavedEdits {
            model.window?.makeKeyAndOrderFront(nil)
            guard model.mayDiscardEdit() else { return false }
        }
        return true
    }
}
