// ABOUTME: Tests for reading a YouTube video's id out of what a user pastes, and for the names a fetched video is kept under.
// ABOUTME: Also covers reading how far a fetch has got from a line the fetching tool prints.

import Foundation
import MutoCore
import Testing

@Suite("Video links")
struct VideoLinkTests {
    @Test("an id is read from the forms a YouTube link takes", arguments: [
        "https://www.youtube.com/watch?v=X64AVDWEu3g",
        "https://www.youtube.com/watch?t=42&v=X64AVDWEu3g&list=PL123",
        "https://youtu.be/X64AVDWEu3g?si=abc",
        "https://m.youtube.com/watch?v=X64AVDWEu3g",
        "https://music.youtube.com/watch?v=X64AVDWEu3g",
        "https://www.youtube.com/shorts/X64AVDWEu3g",
        "https://www.youtube.com/embed/X64AVDWEu3g",
        "https://www.youtube.com/live/X64AVDWEu3g?feature=share",
        "youtube.com/watch?v=X64AVDWEu3g",
        "  X64AVDWEu3g\n"
    ])
    func idFromLink(text: String) {
        #expect(youTubeVideoID(in: text) == "X64AVDWEu3g")
    }

    @Test("an id's link is one the id is read back from")
    func linkToVideo() {
        let link = youTubeLink(toVideo: "X64AVDWEu3g")
        #expect(link?.absoluteString == "https://www.youtube.com/watch?v=X64AVDWEu3g")
        #expect(link.flatMap { youTubeVideoID(in: $0.absoluteString) } == "X64AVDWEu3g")
    }

    @Test("text that names no YouTube video has no id", arguments: [
        "", "hello", "https://example.com/watch?v=X64AVDWEu3g", "https://www.youtube.com/watch?v=short",
        "https://www.youtube.com/channel/UC1234567890", "/Users/me/clips/demo.mp4", "X64AVDWEu3g extra"
    ])
    func noID(text: String) {
        #expect(youTubeVideoID(in: text) == nil)
    }

    @Test("a fetched video is named for its title and id, without the characters a file name cannot hold")
    func fileName() {
        #expect(fetchedVideoName(title: "Why 2/3 of it: works", id: "X64AVDWEu3g", upTo: .p720) == "Why 2-3 of it- works [X64AVDWEu3g]")
        #expect(fetchedVideoName(title: "  ", id: "X64AVDWEu3g", upTo: .p720) == "[X64AVDWEu3g]")
        #expect(fetchedVideoName(title: String(repeating: "a", count: 200), id: "X64AVDWEu3g", upTo: .p720) == String(repeating: "a", count: 80) + " [X64AVDWEu3g]")
    }

    @Test("how far a fetch has got is read from the tool's progress line, by the total it knows or the one it estimates")
    func progress() {
        #expect(fetchFraction(fromProgressLine: "muto-progress 50 200 NA") == 0.25)
        #expect(fetchFraction(fromProgressLine: "muto-progress 50 NA 100.0") == 0.5)
        #expect(fetchFraction(fromProgressLine: "muto-progress 300 200 NA") == 1)
        #expect(fetchFraction(fromProgressLine: "muto-progress 50 NA NA") == nil)
        #expect(fetchFraction(fromProgressLine: "[download] Destination: video.mp4") == nil)
    }

    @Test("the video's title is read whole from the tool's title line, and from no other line")
    func title() {
        #expect(fetchedTitle(fromLine: "muto-title Dirge of Morkai | Part 2  (HD)") == "Dirge of Morkai | Part 2  (HD)")
        #expect(fetchedTitle(fromLine: "muto-title ") == nil)
        #expect(fetchedTitle(fromLine: "muto-titles") == nil)
        #expect(fetchedTitle(fromLine: "[info] muto-title Dirge") == nil)
    }

    @Test("a fetched video's file is told by the id its name ends with")
    func fetchedFile() {
        let file = URL(fileURLWithPath: "/Movies/Muto/Why [X64AVDWEu3g].mp4")
        #expect(isFetchedVideo(file, id: "X64AVDWEu3g", upTo: .p720))
        #expect(!isFetchedVideo(file, id: "Vkfpi2H8tOE", upTo: .p720))
        #expect(!isFetchedVideo(file.deletingPathExtension().appendingPathExtension("json3"), id: "X64AVDWEu3g", upTo: .p720))
    }

    @Test("a video fetched up to another size is another file")
    func sizes() {
        #expect(fetchedVideoName(title: "Why", id: "X64AVDWEu3g", upTo: .p2160) == "Why [X64AVDWEu3g up to 4K]")
        let file = URL(fileURLWithPath: "/Movies/Muto/Why [X64AVDWEu3g up to 1080p].mp4")
        #expect(FetchSize.allCases.filter { isFetchedVideo(file, id: "X64AVDWEu3g", upTo: $0) } == [.p1080])
    }

    @Test("a fetched video's file tells which video it is, whatever size it was fetched up to", arguments: [
        ("Why [X64AVDWEu3g].mp4", "X64AVDWEu3g"), ("Why [not] [X64AVDWEu3g up to 4K].mp4", "X64AVDWEu3g"), ("[X64AVDWEu3g].mp4", "X64AVDWEu3g"),
        ("Why [X64AVDWEu3g up to 5K].mp4", nil), ("Why [X64AVDWEu3g].json3", nil), ("Why [X64AVDWEu3g] cut.mp4", nil), ("talk.mp4", nil)
    ])
    func idOfFile(name: String, id: String?) {
        #expect(fetchedVideoID(of: URL(fileURLWithPath: "/Movies/Muto/" + name)) == id)
    }
}
