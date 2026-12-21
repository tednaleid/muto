// ABOUTME: Fetches a YouTube video with yt-dlp: the picture and the sound as YouTube has them, joined into one MP4, and its word captions.
// ABOUTME: One run of yt-dlp looks the video up, and one more downloads each of its files and its captions.

import Foundation
import MutoCore

/// The folder fetched videos are kept in unless another is given: Muto, in the user's Movies folder.
public func defaultFetchFolder() -> URL {
    let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory())
    return movies.appendingPathComponent("Muto")
}

public struct YTDLPVideoFetcher: VideoFetcher {
    private let tool: YTDLPTool

    /// How much of the whole fetch the picture and the sound are taken to be. The rest is the joining.
    private static let (pictureShare, soundShare) = (0.8, 0.15)
    /// How many times a file is asked for by one link, a second apart, before the link is taken to be no good.
    private static let tries = 5
    /// How many times the video is looked up, each of which gives new links, before YouTube is taken to mean its refusal.
    private static let looks = 3

    /// Where yt-dlp writes what it finds out about a video whose files it is told to name "video".
    private static let factsFile = "video.info.json"

    public init(toolFolder: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        tool = YTDLPTool(folder: toolFolder ?? support.appendingPathComponent("Muto"))
    }

    public func fetch(
        videoID: String, upTo size: FetchSize, into folder: URL, report: @escaping @Sendable (FetchReport) -> Void
    ) async throws -> FetchedVideo {
        do {
            return try await fetchFiles(of: videoID, upTo: size, into: folder, report: report)
        } catch let error as ToolError {
            throw ToolError(description: fetchProblem(fromToolError: error.description))
        }
    }

    private func fetchFiles(
        of videoID: String, upTo size: FetchSize, into folder: URL, report: @escaping @Sendable (FetchReport) -> Void
    ) async throws -> FetchedVideo {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        if let kept = Self.kept(videoID, upTo: size, in: folder) { return kept }
        let program = try await tool.ready { report(.gettingTool) }
        report(.lookingUp)
        // On the disk the video will be kept on, so that it can be moved there whole.
        let scratch = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true)
        defer { try? files.removeItem(at: scratch) }

        let picture = scratch.appendingPathComponent("picture.mp4")
        var sound: URL?
        for look in 1...Self.looks {
            try await lookUp(videoID, in: scratch, with: program) { report(.title($0)) }
            try await downloadCaptions(in: scratch, with: program)
            do {
                let (format, order) = Self.pictureChoice(upTo: size)
                try await download(format, sortedBy: order, to: picture, with: program) {
                    report(.progress(Self.pictureShare * $0))
                }
                sound = try await downloadSound(to: scratch.appendingPathComponent("sound.m4a"), with: program) {
                    report(.progress(Self.pictureShare + Self.soundShare * $0))
                }
                break
            } catch let error as ToolError where saysNotYet(error.description) && look < Self.looks {
                continue
            }
        }

        let title = (try? String(contentsOf: scratch.appendingPathComponent("title.txt"), encoding: .utf8)) ?? ""
        let name = fetchedVideoName(title: title.components(separatedBy: .newlines).first ?? "", id: videoID, upTo: size)
        let video = folder.appendingPathComponent(name).appendingPathExtension("mp4")
        // Joined elsewhere and moved whole, so that a fetch that is stopped leaves no half of a video.
        let joined = scratch.appendingPathComponent("joined.mp4")
        try await joinMedia(video: picture, audio: sound, into: joined)
        try Task.checkCancellation()
        try files.moveItem(at: joined, to: video)
        var captions: URL?
        let words = try files.contentsOfDirectory(at: scratch, includingPropertiesForKeys: nil).first { $0.pathExtension == "json3" }
        if let words {
            let kept = folder.appendingPathComponent(name).appendingPathExtension("json3")
            try? files.moveItem(at: words, to: kept)
            captions = files.fileExists(atPath: kept.path) ? kept : nil
        }
        report(.progress(1))
        return FetchedVideo(video: video, captions: captions)
    }

    /// Which pictures to choose from and the order to prefer them in, as yt-dlp is told them.
    /// H.264 is what every Mac reads, but YouTube has it only up to 1080p. Above that a Mac with a VP9 decoder takes VP9,
    /// which comes in an MP4 only as a stream of pieces. At the same size H.264 is still preferred.
    private static func pictureChoice(upTo size: FetchSize) -> (format: String, order: String) {
        guard size.rawValue > FetchSize.p1080.rawValue, readsVP9 else {
            return ("bv*[vcodec^=avc1][protocol=https]", "res:\(size.rawValue)")
        }
        return ("bv*[vcodec~='^(avc1|vp09)'][ext=mp4][dynamic_range=SDR]", "res:\(size.rawValue),vcodec:h264,fps,proto")
    }

    /// Looks the video up once, which leaves its title and the facts about it, the links to its files among them, in `folder`.
    private func lookUp(_ videoID: String, in folder: URL, with program: URL, titled: @escaping @Sendable (String) -> Void) async throws {
        try await runTool(program, [
            "--no-config", "--no-playlist", "--force-overwrites", "--skip-download", "--write-info-json",
            "-o", "video", "--print-to-file", "%(title)s", "title.txt",
            // Printing a value takes the place of doing the work, unless the work is asked for too.
            "--print", "\(fetchTitleWord) %(title)s", "--no-simulate", "https://www.youtube.com/watch?v=\(videoID)"
        ], in: folder) { line in
            if let title = fetchedTitle(fromLine: line) { titled(title) }
        }
    }

    /// Downloads the video's word captions, if it has any, by the facts the look at the video left.
    private func downloadCaptions(in folder: URL, with program: URL) async throws {
        guard let facts = try? Data(contentsOf: folder.appendingPathComponent(Self.factsFile)), let track = wordCaptionTrack(inFacts: facts) else { return }
        do {
            try await runTool(program, [
                "--no-config", "--load-info-json", Self.factsFile, "--skip-download", "--force-overwrites",
                "--write-auto-subs", "--sub-langs", track, "--sub-format", "json3", "-o", "video"
            ], in: folder)
        } catch is ToolError {
            // Captions are a help and not the point, so the fetch goes on without them.
        }
    }

    /// Downloads the video's sound, or gives nil for a video that has none.
    private func downloadSound(to file: URL, with program: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL? {
        do {
            try await download("ba[ext=m4a][protocol=https]", to: file, with: program, progress: progress)
            return file
        } catch let error as ToolError where saysFormatIsMissing(error.description) {
            return nil
        }
    }

    /// Downloads one of the video's files, by the links the look at the video found. A link can be too new for YouTube to honor.
    /// yt-dlp waits for as long as YouTube says to, but when that was not long enough it gives up, so the file is asked for again.
    private func download(
        _ format: String, sortedBy order: String? = nil, to file: URL, with program: URL, progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let template = "download:\(fetchProgressWord) %(progress.downloaded_bytes)s %(progress.total_bytes)s %(progress.total_bytes_estimate)s"
        for attempt in 1... {
            do {
                try await runTool(program, [
                    "--no-config", "--load-info-json", Self.factsFile, "--newline", "--progress-template", template,
                    // Left to itself, yt-dlp leaves out a piece it cannot get and says nothing.
                    "--concurrent-fragments", "4", "--abort-on-unavailable-fragments", "-f", format, "-o", file.lastPathComponent
                ] + (order.map { ["-S", $0] } ?? []), in: file.deletingLastPathComponent()) { line in
                    if let fraction = fetchFraction(fromProgressLine: line) { progress(fraction) }
                }
                return
            } catch let error as ToolError where saysNotYet(error.description) && attempt < Self.tries {
                try await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// The video with this id as an earlier fetch up to the same size left it in `folder`, found by its name.
    private static func kept(_ videoID: String, upTo size: FetchSize, in folder: URL) -> FetchedVideo? {
        let names = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        guard let video = names.first(where: { isFetchedVideo($0, id: videoID, upTo: size) }) else { return nil }
        let captions = video.deletingPathExtension().appendingPathExtension("json3")
        return FetchedVideo(video: video, captions: FileManager.default.fileExists(atPath: captions.path) ? captions : nil)
    }
}
