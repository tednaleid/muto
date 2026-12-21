// ABOUTME: What a fetch of a video reports as it goes, and the state those reports add up to, with the words that describe it.
// ABOUTME: Also turns the fetching tool's errors into sentences for someone who has never heard of the tool.

import Foundation

public enum FetchReport: Equatable, Sendable {
    /// The program that does the fetching is being downloaded, which happens the first time and when there is a newer one.
    case gettingTool
    /// The video is being looked up.
    case lookingUp
    /// The video's title. It comes again if the fetch starts over.
    case title(String)
    /// How much of the video has been fetched, from 0 to 1.
    case progress(Double)
}

public struct FetchStatus: Equatable, Sendable {
    public private(set) var isGettingTool = false
    public private(set) var title: String?
    /// How much of the video has been fetched, from 0 to 1. Nil until some of it has, since the time before that cannot be told.
    public private(set) var fraction: Double?

    public init() {}

    public mutating func take(_ report: FetchReport) {
        switch report {
        case .gettingTool: isGettingTool = true
        case .lookingUp: isGettingTool = false
        case .title(let title): self.title = title
        case .progress(let fraction): self.fraction = fraction
        }
    }

    public var words: String {
        if isGettingTool { return "Getting yt-dlp, the program that fetches videos. It is about 60 MB, and is kept for next time." }
        return title.map { "Fetching \u{201C}\($0)\u{201D}" } ?? "Finding the video"
    }
}

/// Whether the fetching tool's error says the site refused to hand over a file, which it does while a link is too new to be used.
/// Of a video that comes in pieces, the error says only that a piece was not to be had.
public func saysNotYet(_ error: String) -> Bool { error.contains("HTTP Error 403") || error.contains(missingPiece) }

private let missingPiece = "not found, unable to continue"

/// Whether the fetching tool's error says the video has no file of the kind asked for, as a video without sound has no sound file.
public func saysFormatIsMissing(_ error: String) -> Bool { error.contains("Requested format is not available") }

/// What to tell the user of an error the fetching tool gave.
public func fetchProblem(fromToolError error: String) -> String {
    let known: [(sign: String, problem: String)] = [
        ("confirm your age", "This video is age-restricted, so YouTube gives it only to someone who has signed in. Muto cannot fetch it."),
        ("not a bot", "YouTube is asking this connection to sign in before it gives any video. Try again later."),
        ("Private video", "This video is private."),
        ("HTTP Error 403", "YouTube refused to hand over the video. Try again in a few minutes."),
        (missingPiece, "Part of the video could not be fetched. Try again in a few minutes."),
        ("Requested format is not available", "This video has no picture that Muto can open. A live stream can be fetched once it has ended."),
        ("Unable to download", "YouTube could not be reached. Check the internet connection.")
    ]
    if let match = known.first(where: { error.contains($0.sign) }) { return match.problem }
    // What is left is YouTube's own sentence, after the tool's name for the site and the video, and before advice on the tool's options.
    var sentence = error.replacing(#/^ERROR: /#, with: "").replacing(#/^\[[^\]]*\] [^ ]*: /#, with: "")
    for advice in [" Use --", " See  http", " Also see "] {
        if let start = sentence.range(of: advice) { sentence = String(sentence[..<start.lowerBound]) }
    }
    return sentence
}
