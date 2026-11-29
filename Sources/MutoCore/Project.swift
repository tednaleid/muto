// ABOUTME: The project model: the complete edit of one source, as a value.
// ABOUTME: Every time in a project is a source time; see docs/PROJECT_FORMAT.md.

public enum LoopMode: String, Codable, Sendable {
    /// Plays one time and stops.
    case none
    case forever
    /// Forward then backward, without end.
    case palindrome
}

public struct Project: Equatable, Codable, Sendable {
    /// The kept ranges of source time. Nil keeps the whole source.
    public var segments: [TimeRange]?
    /// How many times faster than the source the output plays, 0.25 to 4.
    public var speed: Double
    /// The part of the source frame to keep, in source pixels. Nil keeps the whole frame.
    public var crop: PixelRect?
    /// Ranges of source time during which a smaller part of the crop is shown.
    public var zoom: [ZoomRegion]
    /// Text drawn over the output, each for a range of source time.
    public var captions: [Caption]
    /// Where and how a caption is drawn unless it sets its own.
    public var captionStyle: CaptionStyle
    /// Nil applies the default rule for the source.
    public var fps: FrameRate?
    public var loop: LoopMode
    /// 1 to 100.
    public var quality: Int
    /// The output's width or height in pixels. Either alone keeps the frame's shape; nil for both keeps its size.
    public var width: Int?
    public var height: Int?
    /// Multiplies the frame's size. Not given together with a width or height.
    public var scale: Double?

    public init(
        segments: [TimeRange]? = nil, speed: Double = 1, crop: PixelRect? = nil, captions: [Caption] = [], captionStyle: CaptionStyle = CaptionStyle(),
        fps: FrameRate? = nil, loop: LoopMode = .forever, quality: Int = 90, width: Int? = nil, height: Int? = nil, scale: Double? = nil,
        zoom: [ZoomRegion] = []
    ) {
        self.segments = segments
        self.speed = speed
        self.crop = crop
        self.captions = captions
        self.captionStyle = captionStyle
        self.fps = fps
        self.loop = loop
        self.quality = quality
        self.width = width
        self.height = height
        self.scale = scale
        self.zoom = zoom
    }
}
