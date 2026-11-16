// ABOUTME: The timeline's layout: segments drawn end to end with a gap at each cut, positions in source time.
// ABOUTME: Pure maths, so the timeline view only draws and forwards pointer positions.

public struct TimelineLayout: Equatable, Sendable {
    public enum Edge: Equatable, Sendable {
        case start
        case end
    }

    public enum Target: Equatable, Sendable {
        case edge(segment: Int, Edge)
        case body(segment: Int)
        case outside
    }

    public var segments: [TimeRange]
    public var pointsPerSecond: Double
    /// Where the first segment starts.
    public var originX: Double
    /// The space drawn at each cut.
    public var gap: Double

    public init(segments: [TimeRange], pointsPerSecond: Double, originX: Double, gap: Double) {
        self.segments = segments
        self.pointsPerSecond = pointsPerSecond
        self.originX = originX
        self.gap = gap
    }

    /// The layout in which the segments exactly fill `width`, less `inset` at each end.
    public static func fitting(_ segments: [TimeRange], width: Double, inset: Double, gap: Double) -> TimelineLayout {
        let seconds = segments.reduce(0) { $0 + $1.duration.seconds }
        let points = width - 2 * inset - gap * Double(max(segments.count - 1, 0))
        let scale = seconds > 0 && points > 0 ? points / seconds : 0
        return TimelineLayout(segments: segments, pointsPerSecond: scale, originX: inset, gap: gap)
    }

    /// The same scale applied to `edited`, placed so that one edge of one segment stays where this layout has it.
    /// Used while the opposite edge is dragged, so that the timeline does not rescale under the pointer.
    public func holding(_ edited: [TimeRange], fixing edge: Edge, ofSegment index: Int) -> TimelineLayout {
        var held = TimelineLayout(segments: edited, pointsPerSecond: pointsPerSecond, originX: originX, gap: gap)
        guard segments.indices.contains(index), edited.indices.contains(index) else { return held }
        let before = span(ofSegment: index)
        let after = held.span(ofSegment: index)
        held.originX += edge == .start ? before.lowerBound - after.lowerBound : before.upperBound - after.upperBound
        return held
    }

    public func span(ofSegment index: Int) -> ClosedRange<Double> {
        let secondsBefore = segments[..<index].reduce(0) { $0 + $1.duration.seconds }
        let start = originX + secondsBefore * pointsPerSecond + gap * Double(index)
        return start...(start + segments[index].duration.seconds * pointsPerSecond)
    }

    /// A time in a cut, or before the first segment, is at the start of the next segment.
    /// A time after the last segment is at its end.
    public func x(for time: Time) -> Double {
        for (index, segment) in segments.enumerated() where time <= segment.end {
            let start = span(ofSegment: index).lowerBound
            return start + max(time.seconds - segment.start.seconds, 0) * pointsPerSecond
        }
        return segments.indices.last.map { span(ofSegment: $0).upperBound } ?? originX
    }

    /// A position in a gap, or before the first segment, is the start of the next segment.
    /// A position after the last segment is its end.
    public func time(atX x: Double) -> Time {
        guard pointsPerSecond > 0 else { return segments.first?.start ?? .zero }
        for (index, segment) in segments.enumerated() {
            let span = span(ofSegment: index)
            if x <= span.upperBound {
                return Time(seconds: segment.start.seconds + max(x - span.lowerBound, 0) / pointsPerSecond)
            }
        }
        return segments.last?.end ?? .zero
    }

    /// The time an edge at `time` reaches when dragged `points` along the timeline.
    public func time(_ time: Time, movedBy points: Double) -> Time {
        guard pointsPerSecond > 0 else { return time }
        return Time(seconds: time.seconds + points / pointsPerSecond)
    }

    /// The nearest edge within `grabDistance`, else the segment under `x`.
    /// An edge's reach is at most a third of its segment, so a narrow segment keeps a body.
    public func target(atX x: Double, grabDistance: Double) -> Target {
        var nearest: (target: Target, distance: Double)?
        var body: Target = .outside
        for index in segments.indices {
            let span = span(ofSegment: index)
            let reach = min(grabDistance, (span.upperBound - span.lowerBound) / 3)
            for (edge, position) in [(Edge.start, span.lowerBound), (Edge.end, span.upperBound)] {
                let distance = abs(x - position)
                if distance <= reach, distance < nearest?.distance ?? .infinity {
                    nearest = (.edge(segment: index, edge), distance)
                }
            }
            if span.contains(x) { body = .body(segment: index) }
        }
        return nearest?.target ?? body
    }
}
