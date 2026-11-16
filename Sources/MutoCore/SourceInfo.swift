// ABOUTME: The facts about a source that the planner needs.
// ABOUTME: A video gives nothing per frame, so reading its facts costs the same for any length.

public struct SourceInfo: Equatable, Codable, Sendable {
    public var duration: Time
    /// The size after the source's rotation is applied.
    public var pixelSize: PixelSize
    /// Frames per second as the source declares it. Zero when unknown.
    public var nominalFrameRate: Double
    /// How long each frame is displayed, in order. Only for a source that lists this cheaply, which a GIF does.
    public var frameDurations: [Time]?

    public init(duration: Time, pixelSize: PixelSize, nominalFrameRate: Double, frameDurations: [Time]? = nil) {
        self.duration = duration
        self.pixelSize = pixelSize
        self.nominalFrameRate = nominalFrameRate
        self.frameDurations = frameDurations
    }
}
