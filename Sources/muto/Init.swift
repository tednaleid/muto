// ABOUTME: `muto init`: prints a project file with the default settings for a source.
// ABOUTME: The output is a starting point to save and edit, and to pass to --project.

import ArgumentParser
import Foundation
import MutoAdapters
import MutoCore

struct Init: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Print a project file with the default settings for a source.")

    @Argument(help: "The video or GIF the project is for.")
    var source: String

    func run() async throws {
        let url = URL(fileURLWithPath: source).standardizedFileURL
        // The source is opened only to refuse one that cannot be read.
        _ = try await openSource(at: url)
        // The path is written whole, since where the printed file will be kept is not known here.
        print(encodeProjectFile(ProjectFile(source: url.path, project: Project())), terminator: "")
    }
}
