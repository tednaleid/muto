// ABOUTME: `muto fetch`: fetches a YouTube video into a file that Muto opens like any other.
// ABOUTME: It prints the file's path, and the path of the video's word captions when it has them.

import ArgumentParser
import Foundation
import MutoAdapters
import MutoCore

struct Fetch: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Fetch a YouTube video into a file Muto can open.")

    @Argument(help: "A link to a YouTube video, or the video's id.")
    var link: String

    @Option(name: [.short, .long], help: "The folder to keep the video in. Defaults to Muto in the Movies folder.")
    var folder: String?

    @Option(help: "The largest size to fetch, as the length of the shorter side: \(FetchSize.allCases.map { String($0.rawValue) }.joined(separator: ", ")).")
    var size: FetchSize = .p720

    func run() async throws {
        guard let id = youTubeVideoID(in: link) else {
            throw ValidationError("\(link) is not a link to a YouTube video or a video's id.")
        }
        let into = folder.map { URL(fileURLWithPath: $0) } ?? defaultFetchFolder()
        let fetched = try await YTDLPVideoFetcher().fetch(videoID: id, upTo: size, into: into) { report in
            var status = FetchStatus()
            status.take(report)
            let line = if case .progress(let fraction) = report { "\rFetching \(Int(fraction * 100))%" } else { status.words + "\n" }
            FileHandle.standardError.write(Data(line.utf8))
        }
        FileHandle.standardError.write(Data("\n".utf8))
        print(fetched.video.path)
        if let captions = fetched.captions { print(captions.path) }
    }
}

extension FetchSize: ExpressibleByArgument {}
