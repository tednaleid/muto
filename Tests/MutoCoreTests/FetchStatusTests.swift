// ABOUTME: Tests for what a fetch says as it goes, and for the sentences its errors become.
// ABOUTME: The errors are lines yt-dlp printed.

import MutoCore
import Testing

@Suite("Fetch status")
struct FetchStatusTests {
    @Test("the words follow the fetch: getting the tool, finding the video, then its title")
    func words() {
        var status = FetchStatus()
        #expect(status.words == "Finding the video")
        status.take(.gettingTool)
        #expect(status.words.hasPrefix("Getting yt-dlp"))
        status.take(.lookingUp)
        #expect(status.words == "Finding the video")
        #expect(status.fraction == nil)
        status.take(.title("O Superman"))
        status.take(.progress(0.5))
        #expect(status.words == "Fetching \u{201C}O Superman\u{201D}")
        #expect(status.fraction == 0.5)
    }

    @Test("an error is told in a sentence that names no option of the tool", arguments: [
        ("ERROR: [youtube] aaaaaaaaaaa: This video is unavailable", "This video is unavailable"),
        ("ERROR: [youtube] jfKfPfyJRdk: This live stream recording is not available.", "This live stream recording is not available."),
        ("ERROR: [youtube] abc: Join this channel. Use --cookies for the authentication. See  https://x", "Join this channel."),
        ("ditto: cannot open the archive", "ditto: cannot open the archive")
    ])
    func sentence(error: String, problem: String) {
        #expect(fetchProblem(fromToolError: error) == problem)
    }

    @Test("an error with a known cause says what the cause is", arguments: [
        ("ERROR: [youtube] abc: Sign in to confirm your age. This video may be inappropriate. Use --cookies", "age-restricted"),
        ("ERROR: [youtube] abc: Sign in to confirm you\u{2019}re not a bot. Use --cookies", "Try again later"),
        ("ERROR: [youtube] abc: Private video. Sign in if you've been granted access", "is private"),
        ("ERROR: unable to download video data: HTTP Error 403: Forbidden", "refused"),
        ("ERROR: fragment 2 not found, unable to continue", "Part of the video"),
        ("ERROR: [youtube] abc: Requested format is not available. Use --list-formats", "live stream"),
        ("ERROR: [youtube] abc: Unable to download API page: Failed to establish a new connection", "internet connection")
    ])
    func knownCause(error: String, words: String) {
        #expect(fetchProblem(fromToolError: error).contains(words))
    }

    @Test("a refusal and a missing kind of file are told from other errors")
    func kinds() {
        let refusal = "ERROR: unable to download video data: HTTP Error 403: Forbidden"
        let missing = "ERROR: [youtube] X64AVDWEu3g: Requested format is not available. Use --list-formats for a list of available formats"
        let other = "ERROR: [youtube] X64AVDWEu3g: Private video"
        #expect([refusal, missing, other].map(saysNotYet) == [true, false, false])
        #expect(saysNotYet("ERROR: fragment 2 not found, unable to continue"))
        #expect([refusal, missing, other].map(saysFormatIsMissing) == [false, true, false])
    }
}
