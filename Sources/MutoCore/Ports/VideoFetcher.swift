// ABOUTME: The port for fetching a video that is named by an id on a video site, into files Muto can open.
// ABOUTME: An adapter does the fetching; Core reads the id from what the user gave and names the files.

import Foundation

/// A fetched video: its file, and the file of its captions when the site had any with a time for each word.
public struct FetchedVideo: Equatable, Sendable {
    public let video: URL
    public let captions: URL?

    public init(video: URL, captions: URL?) {
        self.video = video
        self.captions = captions
    }
}

public protocol VideoFetcher: Sendable {
    /// Fetches the YouTube video with this id into `folder`, or finds it there when it was fetched before.
    /// The largest picture there is up to `size` is taken. `report` is called as the fetch goes on.
    func fetch(
        videoID: String, upTo size: FetchSize, into folder: URL, report: @escaping @Sendable (FetchReport) -> Void
    ) async throws -> FetchedVideo
}
