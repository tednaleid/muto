// ABOUTME: The project model: the complete edit of one source, as a value.
// ABOUTME: Every time in a project is a source time; see docs/PROJECT_FORMAT.md.

public enum LoopMode: String, Codable, Sendable {
    case none
    case forever
}

public struct Project: Equatable, Codable, Sendable {
    /// The kept ranges of source time. Nil keeps the whole source.
    public var segments: [TimeRange]?
    /// Output frames per second. Nil applies the default rule for the source.
    public var fps: Double?
    public var loop: LoopMode
    /// 1 to 100.
    public var quality: Int

    public init(segments: [TimeRange]? = nil, fps: Double? = nil, loop: LoopMode = .forever, quality: Int = 90) {
        self.segments = segments
        self.fps = fps
        self.loop = loop
        self.quality = quality
    }
}
