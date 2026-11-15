// ABOUTME: The facts about a source that the planner needs.
// ABOUTME: None of them is per frame, so reading them costs the same for any source length.

public struct SourceInfo: Equatable, Codable, Sendable {
    public var duration: Time
    /// The size after the source's rotation is applied.
    public var pixelSize: PixelSize
    /// Frames per second as the source declares it. Zero when unknown.
    public var nominalFrameRate: Double

    public init(duration: Time, pixelSize: PixelSize, nominalFrameRate: Double) {
        self.duration = duration
        self.pixelSize = pixelSize
        self.nominalFrameRate = nominalFrameRate
    }
}
