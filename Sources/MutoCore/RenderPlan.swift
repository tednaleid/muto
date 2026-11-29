// ABOUTME: The render plan: the ordered output frames derived from a project and its source.
// ABOUTME: The preview, the CLI and export all consume this one value; playback's has delays that are not rounded to the format's units.

public struct PlannedFrame: Equatable, Codable, Sendable {
    /// The source time to sample. The frame shown is the one whose display interval contains it.
    public var sourceTime: Time
    /// How long the frame is displayed, already quantised for the output format.
    public var delay: Time

    public init(sourceTime: Time, delay: Time) {
        self.sourceTime = sourceTime
        self.delay = delay
    }
}

public struct RenderPlan: Equatable, Codable, Sendable {
    public var outputSize: PixelSize
    /// The part of the source frame that is scaled to the output size. Nil is the whole frame.
    public var crop: PixelRect?
    /// The zoom regions, which give each frame its viewport by its source time. Nil when every frame shows the whole crop.
    public var zoom: PlannedZoom?
    /// Drawn over each frame whose source time is in the caption's range.
    public var captions: [PlannedCaption]
    public var loopsForever: Bool
    public var frames: [PlannedFrame]

    public init(
        outputSize: PixelSize, crop: PixelRect? = nil, zoom: PlannedZoom? = nil, captions: [PlannedCaption] = [], loopsForever: Bool,
        frames: [PlannedFrame]
    ) {
        self.outputSize = outputSize
        self.crop = crop
        self.zoom = zoom
        self.captions = captions
        self.loopsForever = loopsForever
        self.frames = frames
    }

    public var duration: Time {
        Time(seconds: frames.reduce(0) { $0 + $1.delay.seconds })
    }
}

extension RenderPlan {
    /// The index of the last frame whose source time is at or before `sourceTime`, or 0 if none is.
    /// A palindrome's frames are looked for among those that go forward, so that playback from the one found goes forward too.
    public func frameIndex(forSourceTime sourceTime: Time) -> Int {
        frames.prefix(forwardFrameCount(of: self)).lastIndex { $0.sourceTime <= sourceTime } ?? 0
    }
}
