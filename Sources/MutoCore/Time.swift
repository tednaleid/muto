// ABOUTME: A position or duration in seconds, and a half-open range between two positions.
// ABOUTME: Core's own time types, so that no media framework type appears in the model.

public struct Time: Hashable, Comparable, Codable, Sendable {
    public var seconds: Double

    public init(seconds: Double) {
        self.seconds = seconds
    }

    public static let zero = Time(seconds: 0)

    public static func < (lhs: Time, rhs: Time) -> Bool {
        lhs.seconds < rhs.seconds
    }
}

public struct TimeRange: Hashable, Codable, Sendable {
    public var start: Time
    public var end: Time

    public init(start: Time, end: Time) {
        self.start = start
        self.end = end
    }

    public var duration: Time {
        Time(seconds: end.seconds - start.seconds)
    }

    public var isEmpty: Bool {
        end <= start
    }

    /// The end is excluded, so touching ranges share no time.
    public func contains(_ time: Time) -> Bool {
        start <= time && time < end
    }
}
