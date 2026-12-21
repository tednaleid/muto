// ABOUTME: The edit windows that are open, each with a model of its own, and which of them is in front.
// ABOUTME: It decides which window a file opens in: the one that has it, one with nothing open, or a window made for it.

import AppKit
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
    /// Whether the next window made is to ask for a link.
    private var asksForLink = false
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
        if !waiting.isEmpty {
            model.openReportingErrors(waiting.removeFirst())
        } else if asksForLink {
            asksForLink = false
            model.askForLink()
        }
    }

    func cameToFront(_ model: AppModel) {
        if models.contains(where: { $0 === model }) { front = model }
    }

    /// Lets go of a closed window's model, and stops what it was playing, fetching or encoding.
    func closed(_ model: AppModel) {
        model.setPlaying(false)
        model.stopOpening()
        model.outputTask?.cancel()
        models.removeAll { $0 === model }
        // The window that takes its place in front may have said so already, or may say so next.
        if front === model { front = models.first { $0.window?.isMainWindow == true } ?? models.last }
    }

    /// Opens a file the user chose. A window that has the file comes to the front. Otherwise it opens in a window with nothing open,
    /// the asking window first, or in a window made for it. Subtitles are added to the edit in the asking window, or the front one,
    /// unless something is still being opened there. A fetched video whose file is gone is fetched again, up to the size now chosen.
    func open(_ url: URL, from asker: AppModel? = nil) {
        let url = Self.linkToLostVideo(url) ?? url
        let asker = asker.flatMap { asker in models.contains { $0 === asker } ? asker : nil }
        if AppModel.isSubtitles(url), let target = asker ?? front, target.opening == nil {
            target.openReportingErrors(url)
            return
        }
        if url.isFileURL, !AppModel.isSubtitles(url) {
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            refreshRecentFiles()
        }
        if let holder = models.first(where: { $0.holds(url) }) {
            bringForward(holder)
            // An empty window that a link was given in has nothing left to do.
            if !url.isFileURL, let asker, asker.isEmpty { asker.window?.close() }
        } else if let empty = emptyWindow(askedBy: asker) {
            empty.openReportingErrors(url)
            bringForward(empty)
        } else {
            waiting.append(url)
            openWindow?()
        }
    }

    /// The link to the video `file` was fetched from, when the file is not there any more. The system follows a recent file into the Trash,
    /// where an app may not read it.
    private static func linkToLostVideo(_ file: URL) -> URL? {
        guard file.isFileURL, let id = fetchedVideoID(of: file) else { return nil }
        let isThere = FileManager.default.fileExists(atPath: file.path) && !file.pathComponents.contains(".Trash")
        return isThere ? nil : youTubeLink(toVideo: id)
    }

    /// A window of an app that is not active does not say that it came to the front, so it is taken as the front one here.
    private func bringForward(_ model: AppModel) {
        model.window?.makeKeyAndOrderFront(nil)
        front = model
    }

    func chooseSource() {
        current.chooseSource()
    }

    /// Brings forward a window with nothing open, or makes one, for the user to give a YouTube video's link in.
    func askForLink() {
        if let empty = emptyWindow() {
            bringForward(empty)
            empty.askForLink()
        } else {
            asksForLink = true
            openWindow?()
        }
    }

    /// The model of a window with nothing open: the asking window's first, then the front one's.
    private func emptyWindow(askedBy asker: AppModel? = nil) -> AppModel? {
        ([asker, front].compactMap { $0 } + models).first { $0.isEmpty }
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
