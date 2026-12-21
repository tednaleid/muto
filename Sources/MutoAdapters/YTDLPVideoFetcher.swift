// ABOUTME: Fetches a YouTube video with yt-dlp: the picture and the sound as YouTube has them, joined into one MP4, and its word captions.
// ABOUTME: It keeps its own copy of yt-dlp, downloaded when first needed and brought up to date when it has grown old.

import Foundation
import MutoCore

/// The folder fetched videos are kept in unless another is given: Muto, in the user's Movies folder.
public func defaultFetchFolder() -> URL {
    let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory())
    return movies.appendingPathComponent("Muto")
}

public struct YTDLPVideoFetcher: VideoFetcher {
    /// Where the copy of yt-dlp is kept.
    private let tool: URL

    /// The newest release of yt-dlp for macOS, as its makers publish it.
    private static let release = URL(string: "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos")
    /// YouTube changes often enough that a copy this old may no longer work.
    private static let oldAfter: TimeInterval = 7 * 24 * 60 * 60
    /// The tallest picture fetched. A GIF is rarely wanted larger, and a taller picture is a much larger file.
    private static let tallest = 720
    /// How much of the whole fetch the picture's file and the sound's file are taken to be. The rest is the joining.
    private static let shares = [0.8, 0.15]

    public init(toolFolder: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        tool = (toolFolder ?? support.appendingPathComponent("Muto")).appendingPathComponent("yt-dlp")
    }

    public func fetch(
        videoID: String, into folder: URL, titled: @escaping @Sendable (String) -> Void, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> FetchedVideo {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        if let kept = Self.kept(videoID, in: folder) { return kept }
        try await readyTool()
        let scratch = files.temporaryDirectory.appendingPathComponent("muto-fetch-\(UUID().uuidString)")
        try files.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: scratch) }

        let link = "https://www.youtube.com/watch?v=\(videoID)"
        let stages = FetchStages(shares: Self.shares, report: progress)
        // H.264 and AAC are what every Mac reads. Each comes as a file of its own, which needs no other tool to fetch.
        let formats = "bv*[vcodec^=avc1][height<=\(Self.tallest)][protocol=https],ba[ext=m4a][protocol=https]"
        let template = "download:\(fetchProgressWord) %(progress.downloaded_bytes)s %(progress.total_bytes)s %(progress.total_bytes_estimate)s"
        let download = [
            "--no-config", "--no-playlist", "--newline", "--progress-template", template, "-f", formats,
            "-o", "%(format_id)s.%(ext)s", "--print-to-file", "%(title)s", "title.txt",
            // Printing a value silences the rest of the output, progress included, unless that is asked for too.
            "--print", "before_dl:\(fetchTitleWord) %(title)s", "--no-quiet", "--progress", link
        ]
        let read: @Sendable (String) -> Void = { line in
            if let title = fetchedTitle(fromLine: line) { titled(title) } else { stages.read(line) }
        }
        do {
            try await runTool(tool, download, in: scratch, eachLine: read)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // YouTube now and then refuses the video's data to a request it has just answered, and gives it to the next.
            try await runTool(tool, download, in: scratch, eachLine: read)
        }
        // Captions are a help and not the point: a video without them, or a refusal to hand them over, leaves the video fetched.
        try? await runTool(tool, [
            "--no-config", "--no-playlist", "--skip-download", "--write-auto-subs", "--sub-langs", "en-orig", "--sub-format", "json3",
            "-o", "captions", link
        ], in: scratch)

        let fetched = (try? files.contentsOfDirectory(at: scratch, includingPropertiesForKeys: nil)) ?? []
        guard let picture = fetched.first(where: { $0.pathExtension == "mp4" }) else {
            throw ToolError(description: "YouTube gave no picture that a Mac can read for \(videoID)")
        }
        let title = (try? String(contentsOf: scratch.appendingPathComponent("title.txt"), encoding: .utf8)) ?? ""
        let name = fetchedVideoName(title: title.components(separatedBy: .newlines).first ?? "", id: videoID)
        let video = folder.appendingPathComponent(name).appendingPathExtension("mp4")
        // Joined beside where it will be kept and moved there whole, so that a fetch that is stopped leaves no half of a video.
        let joined = scratch.appendingPathComponent("joined.mp4")
        try await joinMedia(video: picture, audio: fetched.first { $0.pathExtension == "m4a" }, into: joined)
        try files.moveItem(at: joined, to: video)
        var captions: URL?
        if let words = fetched.first(where: { $0.pathExtension == "json3" }) {
            let kept = folder.appendingPathComponent(name).appendingPathExtension("json3")
            try? files.moveItem(at: words, to: kept)
            captions = files.fileExists(atPath: kept.path) ? kept : nil
        }
        progress(1)
        return FetchedVideo(video: video, captions: captions)
    }

    /// The video with this id as an earlier fetch left it in `folder`, found by the id in its name.
    private static func kept(_ videoID: String, in folder: URL) -> FetchedVideo? {
        let names = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        guard let video = names.first(where: { $0.lastPathComponent.hasSuffix("[\(videoID)].mp4") }) else { return nil }
        let captions = video.deletingPathExtension().appendingPathExtension("json3")
        return FetchedVideo(video: video, captions: FileManager.default.fileExists(atPath: captions.path) ? captions : nil)
    }

    /// Downloads yt-dlp when there is no copy, and has an old copy bring itself up to date.
    private func readyTool() async throws {
        let files = FileManager.default
        guard files.fileExists(atPath: tool.path) else {
            guard let release = Self.release else { return }
            try files.createDirectory(at: tool.deletingLastPathComponent(), withIntermediateDirectories: true)
            let (downloaded, response) = try await URLSession.shared.download(from: release)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw ToolError(description: "yt-dlp, which fetches the video, could not be downloaded")
            }
            try files.moveItem(at: downloaded, to: tool)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
            return
        }
        let changed = (try? files.attributesOfItem(atPath: tool.path)[.modificationDate] as? Date) ?? .distantPast
        guard Date().timeIntervalSince(changed) > Self.oldAfter else { return }
        // A copy that cannot be brought up to date may still work, so the fetch goes on with it.
        try? await runTool(tool, ["--no-config", "--update"], in: tool.deletingLastPathComponent())
        try? files.setAttributes([.modificationDate: Date()], ofItemAtPath: tool.path)
    }
}

/// Turns the progress of each file a fetch downloads, one after another, into the progress of the whole fetch.
private final class FetchStages: @unchecked Sendable {
    private let shares: [Double]
    private let report: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var stage = 0
    private var last = 0.0

    init(shares: [Double], report: @escaping @Sendable (Double) -> Void) {
        self.shares = shares
        self.report = report
    }

    func read(_ line: String) {
        guard let fraction = fetchFraction(fromProgressLine: line) else { return }
        lock.lock()
        // A file's progress that falls back is the next file's beginning.
        if fraction < last, stage < shares.count - 1 { stage += 1 }
        last = fraction
        let whole = shares.prefix(stage).reduce(0, +) + shares[stage] * fraction
        lock.unlock()
        report(whole)
    }
}
