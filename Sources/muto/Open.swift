// ABOUTME: `muto open`: opens a video, GIF, project or subtitle file, or a YouTube video from its link, in the Muto app.
// ABOUTME: The app does the rest, so a video that has to be fetched is fetched there, up to the size chosen in its settings.

import AppKit
import ArgumentParser
import MutoCore

struct Open: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Open a file or a YouTube video in the Muto app.")

    @Argument(help: "A video, GIF, project or subtitle file, or a link to a YouTube video, or the video's id.")
    var source: String

    /// A debug build of the command opens the debug build of the app.
    #if DEBUG
    private static let app = "com.naleid.muto.debug"
    #else
    private static let app = "com.naleid.muto"
    #endif

    func run() async throws {
        let url = try whatToOpen()
        guard let app = Self.appLocation() else {
            throw ValidationError("The Muto app is not installed.")
        }
        _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    /// The copy of the app that is running, or else the one the system would start.
    private static func appLocation() -> URL? {
        NSRunningApplication.runningApplications(withBundleIdentifier: app).first?.bundleURL
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)
    }

    /// A file that is there is meant before a video whose id is the same as its name.
    private func whatToOpen() throws -> URL {
        let file = URL(fileURLWithPath: source)
        if FileManager.default.fileExists(atPath: file.path) { return file }
        if let link = youTubeVideoID(in: source).flatMap(youTubeLink(toVideo:)) { return link }
        throw ValidationError("\(source) is not a file, a link to a YouTube video or a video's id.")
    }
}
