// ABOUTME: How an output format represents frame delays: its unit, its minimum and its fastest rate.
// ABOUTME: The planner quantises delays with this, so format timing rules stay out of the encoders.

public struct TimingModel: Equatable, Sendable {
    public var unitsPerSecond: Int
    public var minimumDelayUnits: Int
    public var maximumFrameRate: Double?

    public init(unitsPerSecond: Int, minimumDelayUnits: Int, maximumFrameRate: Double?) {
        self.unitsPerSecond = unitsPerSecond
        self.minimumDelayUnits = minimumDelayUnits
        self.maximumFrameRate = maximumFrameRate
    }

    /// GIF delays are whole centiseconds, and browsers slow down anything under two.
    public static let gif = TimingModel(unitsPerSecond: 100, minimumDelayUnits: 2, maximumFrameRate: 50)
}
