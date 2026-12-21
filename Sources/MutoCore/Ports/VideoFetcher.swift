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
    /// `titled` is called with the video's title once it is known, which is before the video is fetched, and again if the fetch starts over.
    /// `progress` is called with how far the fetch has got, from 0 to 1.
    func fetch(
        videoID: String, into folder: URL, titled: @escaping @Sendable (String) -> Void, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> FetchedVideo
}
