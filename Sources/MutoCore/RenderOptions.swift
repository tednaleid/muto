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

    public func project() throws(OptionError) -> Project {
        var project = Project()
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
        project.crop = try crop.map { text throws(OptionError) in try parseCrop(text) }
        project.width = width
        project.height = height
        project.scale = scale
        return project
    }
}

public func defaultOutputURL(forSource source: URL, fileExtension: String) -> URL {
    let name = source.deletingPathExtension().lastPathComponent + "-edited"
    return source.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension(fileExtension)
}
