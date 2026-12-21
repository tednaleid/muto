// ABOUTME: Opening a YouTube video from its link: the video is fetched into a file, which then opens like any other.
// ABOUTME: The fetch shows how far it has got in the empty window and can be stopped there.

import AppKit
import MutoAdapters
import MutoCore

struct NotAVideoLink: Error, CustomStringConvertible {
    let text: String
    var description: String { "\(text) is not a link to a YouTube video" }
}

/// The empty window's field for a link to a YouTube video.
struct LinkEntry {
    var text = ""
    /// Counts the times the user asked to give a link, each of which puts the insertion point in the field.
    var asks = 0
}

extension AppModel {
    private static let fetcher: any VideoFetcher = YTDLPVideoFetcher()

    /// Fetches the video `link` names, opens its file, and offers its word captions when it came with them.
    func openFetched(_ link: URL) async throws {
        guard let id = youTubeVideoID(in: link.absoluteString) else { throw NotAVideoLink(text: link.absoluteString) }
        fetchProgress = 0
        defer { (fetchProgress, fetchTitle) = (nil, nil) }
        let fetched = try await Self.fetcher.fetch(videoID: id, into: defaultFetchFolder(), titled: { title in
            Task { @MainActor [weak self] in
                // A report that arrives after the fetch has ended says nothing.
                if self?.fetchProgress != nil { self?.fetchTitle = title }
            }
        }, progress: { fraction in
            Task { @MainActor [weak self] in
                if self?.fetchProgress != nil { self?.fetchProgress = fraction }
            }
        })
        try await open(fetched.video, editing: Preferences.newProject)
        projectFile = nil
        NSDocumentController.shared.noteNewRecentDocumentURL(fetched.video)
        recentFiles = NSDocumentController.shared.recentDocumentURLs
        if let captions = fetched.captions { subtitleOffer = captions }
    }

    /// Puts the insertion point in the field for a link, with the link in it that the user has copied, if any.
    func askForLink() {
        if let copied = NSPasteboard.general.string(forType: .string), youTubeVideoID(in: copied) != nil {
            linkEntry.text = copied.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        linkEntry.asks += 1
    }

    /// Opens the video the typed link names.
    func openTypedLink() {
        guard let link = youTubeVideoID(in: linkEntry.text).flatMap(youTubeLink(toVideo:)) else {
            errorMessage = "\(NotAVideoLink(text: linkEntry.text))"
            return
        }
        openChosen(link)
    }

    func stopOpening() {
        openingTask?.cancel()
    }
}
