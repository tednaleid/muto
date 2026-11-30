// ABOUTME: Turns command-line option text into a project, and names the default output file.
// ABOUTME: Pure functions, so the CLI holds no logic of its own.

import Foundation

public struct OptionError: Error, Equatable, CustomStringConvertible {
    public var description: String
}

/// Parses `start:end` in seconds. An omitted start is zero; an omitted end runs to the end of the source.
public func parseTimeRange(_ text: String) throws(OptionError) -> TimeRange {
    let parts = text.split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count == 2, !(parts[0].isEmpty && parts[1].isEmpty) else {
        throw OptionError(description: "'\(text)' is not a time range; write start:end in seconds, for example 1.5:4")
    }
    func seconds(_ part: Substring, whenEmpty fallback: Double) throws(OptionError) -> Double {
        if part.isEmpty { return fallback }
        guard let value = Double(part), value.isFinite else {
            throw OptionError(description: "'\(part)' in '\(text)' is not a number of seconds")
        }
        return value
    }
    return TimeRange(
        start: Time(seconds: try seconds(parts[0], whenEmpty: 0)),
        end: Time(seconds: try seconds(parts[1], whenEmpty: .infinity))
    )
}

/// Parses `x,y,width,height` in source pixels.
public func parseCrop(_ text: String) throws(OptionError) -> PixelRect {
    let numbers = text.split(separator: ",", omittingEmptySubsequences: false).compactMap { Int($0) }
    guard numbers.count == 4, text.split(separator: ",", omittingEmptySubsequences: false).count == 4 else {
        throw OptionError(description: "'\(text)' is not a crop; write x,y,width,height in source pixels, for example 0,0,640,360")
    }
    return PixelRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
}

/// Parses `start:end:text`, with the times as in a time range. The text is everything after the second colon.
public func parseCaption(_ text: String) throws(OptionError) -> Caption {
    let parts = text.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
    guard parts.count == 3, !parts[2].isEmpty else {
        throw OptionError(description: "'\(text)' is not a caption; write start:end:text with the times in seconds, for example 1.5:4:Hello")
    }
    return Caption(text: String(parts[2]), range: try parseTimeRange("\(parts[0]):\(parts[1])"))
}

public struct RenderOptions: Equatable, Sendable {
    public var trim: String?
    /// The parts to keep, each written start:end. Not given together with a trim.
    public var segments: [String]
    public var speed: Double?
    /// The part of the frame to keep, written x,y,width,height.
    public var crop: String?
    /// A number of frames per second, or `source`.
    public var fps: String?
    public var loop: String?
    public var quality: Int?
    public var width: Int?
    public var height: Int?
    public var scale: Double?
    /// Captions, each written start:end:text.
    public var captions: [String] = []
    /// Captions read from a subtitle file. They come before those written out.
    public var subtitles: [Caption] = []
    /// The style every caption has: its text's height as a fraction of the output's, its color as #RRGGBB,
    /// and the center of its text written x,y as fractions of the frame.
    public var captionSize: Double?
    public var captionColor: String?
    public var captionPosition: String?

    public init(
        trim: String? = nil, segments: [String] = [], speed: Double? = nil, crop: String? = nil, fps: String? = nil, loop: String? = nil, quality: Int? = nil,
        width: Int? = nil, height: Int? = nil, scale: Double? = nil
    ) {
        self.trim = trim
        self.segments = segments
        self.speed = speed
        self.crop = crop
        self.fps = fps
        self.loop = loop
        self.quality = quality
        self.width = width
        self.height = height
        self.scale = scale
    }

    /// `base` with what the options name changed. A width, height or scale replaces all three of the base's, since they
    /// are one choice, and captions replace the base's.
    public func project(over base: Project = Project()) throws(OptionError) -> Project {
        var project = base
        if trim != nil, !segments.isEmpty {
            throw OptionError(description: "give --trim or --segment, not both")
        }
        if let trim {
            project.segments = [try parseTimeRange(trim)]
        }
        if !segments.isEmpty {
            project.segments = try segments.map { text throws(OptionError) in try parseTimeRange(text) }
        }
        if let fps {
            guard let rate = fps == "source" ? FrameRate.source : Double(fps).map(FrameRate.fixed) else {
                throw OptionError(description: "'\(fps)' is not a frame rate; write a number, or source to keep a GIF's own frames")
            }
            project.fps = rate
        }
        if let loop {
            guard let mode = LoopMode(rawValue: loop) else {
                throw OptionError(description: "'\(loop)' is not a loop mode; use none, forever or palindrome")
            }
            project.loop = mode
        }
        if let speed {
            project.speed = speed
        }
        if let quality {
            project.quality = quality
        }
        try setFrame(of: &project)
        try addCaptions(to: &project)
        return project
    }

    private func setFrame(of project: inout Project) throws(OptionError) {
        if let crop {
            project.crop = try parseCrop(crop)
        }
        if width != nil || height != nil || scale != nil {
            project.width = width
            project.height = height
            project.scale = scale
        }
    }

    private func addCaptions(to project: inout Project) throws(OptionError) {
        if !subtitles.isEmpty || !captions.isEmpty {
            project.captions = try subtitles + captions.map { text throws(OptionError) in try parseCaption(text) }
        }
        if let captionSize {
            project.captionStyle.size = captionSize
        }
        if let captionColor {
            project.captionStyle.color = captionColor
        }
        if let captionPosition {
            let parts = captionPosition.split(separator: ",", omittingEmptySubsequences: false).map { Double($0) }
            guard parts.count == 2, let x = parts[0], let y = parts[1] else {
                throw OptionError(description: "'\(captionPosition)' is not a position; write x,y as fractions of the frame, for example 0.5,0.9")
            }
            project.captionStyle.x = x
            project.captionStyle.y = y
        }
    }
}

/// Where the source named in a project file is: at its path when that is absolute, and otherwise from the file's folder.
public func sourceURL(named source: String, inProjectFileAt file: URL) -> URL {
    URL(fileURLWithPath: source, relativeTo: file.deletingLastPathComponent()).standardizedFileURL
}

/// How a project file at `file` names `source`: by its name when they share a folder, and otherwise by its whole path.
public func sourceName(of source: URL, inProjectFileAt file: URL) -> String {
    let sharesFolder = source.deletingLastPathComponent().standardizedFileURL.path == file.deletingLastPathComponent().standardizedFileURL.path
    return sharesFolder ? source.lastPathComponent : source.standardizedFileURL.path
}

/// The extension of a project file's name.
public let projectFileExtension = "muto"

public func defaultProjectFileURL(forSource source: URL) -> URL {
    source.deletingPathExtension().appendingPathExtension(projectFileExtension)
}

public func defaultOutputURL(forSource source: URL, fileExtension: String) -> URL {
    let name = source.deletingPathExtension().lastPathComponent + "-muto"
    return source.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension(fileExtension)
}

/// `url` when no file is there. When one is, the same name with the first number from 2 that no file has, as in "demo-muto 2.gif".
public func unusedURL(startingFrom url: URL, isTaken: (URL) -> Bool) -> URL {
    guard isTaken(url) else { return url }
    let folder = url.deletingLastPathComponent()
    let name = url.deletingPathExtension().lastPathComponent
    var number = 2
    while true {
        let candidate = folder.appendingPathComponent("\(name) \(number)").appendingPathExtension(url.pathExtension)
        if !isTaken(candidate) { return candidate }
        number += 1
    }
}
