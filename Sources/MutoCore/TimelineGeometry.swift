// ABOUTME: The mapping between source time and horizontal position on the timeline.
// ABOUTME: Pure maths, so the timeline view only draws and forwards pointer positions.

public struct TimelineGeometry: Equatable, Sendable {
    public enum Target: Equatable, Sendable {
        case trimStart
        case trimEnd
        case playhead
    }

    public var duration: Time
    /// The full width of the timeline view.
    public var width: Double
    /// The margin at each end, so a handle at the very start or end stays reachable.
    public var inset: Double

    public init(duration: Time, width: Double, inset: Double) {
        self.duration = duration
        self.width = width
        self.inset = inset
    }

    private var usableWidth: Double { max(width - 2 * inset, 0) }

    public func x(for time: Time) -> Double {
        guard duration.seconds > 0 else { return inset }
        let fraction = min(max(time.seconds / duration.seconds, 0), 1)
        return inset + fraction * usableWidth
    }

    public func time(atX x: Double) -> Time {
        guard duration.seconds > 0, usableWidth > 0 else { return .zero }
        let fraction = min(max((x - inset) / usableWidth, 0), 1)
        return Time(seconds: fraction * duration.seconds)
    }

    /// The nearer trim handle if one is within `grabDistance`; otherwise the playhead.
    public func target(atX x: Double, trimStart: Time, trimEnd: Time, grabDistance: Double) -> Target {
        let toStart = abs(x - self.x(for: trimStart))
        let toEnd = abs(x - self.x(for: trimEnd))
        guard min(toStart, toEnd) <= grabDistance else { return .playhead }
        return toStart <= toEnd ? .trimStart : .trimEnd
    }
}
