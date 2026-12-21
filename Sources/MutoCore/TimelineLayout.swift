// ABOUTME: The timeline's layout: source time mapped to a straight line, with segments and cuts as spans on it.
// ABOUTME: Pure math, so the timeline view only draws and forwards pointer positions.

/// Absorbs floating-point error when two source times are compared.
let timeTolerance = 1e-9

/// The removed ranges of a source: before the first segment, between segments, and after the last.
/// Two segments that touch have no cut between them.
public func cuts(around segments: [TimeRange], in duration: Time) -> [TimeRange] {
    var cuts: [TimeRange] = []
    var covered = Time.zero
    for segment in segments {
        if segment.start.seconds - covered.seconds > timeTolerance {
            cuts.append(TimeRange(start: covered, end: segment.start))
        }
        covered = max(covered, segment.end)
    }
    if duration.seconds - covered.seconds > timeTolerance {
        cuts.append(TimeRange(start: covered, end: duration))
    }
    return cuts
}

/// An edge within reach of a pointer position.
private struct EdgeHit {
    var target: TimelineLayout.Target
    var distance: Double
    /// Whether the position is inside the edge's own segment.
    var inside: Bool

    /// An edge of the segment under the pointer wins; otherwise the nearer edge does.
    func beats(_ other: EdgeHit) -> Bool {
        inside != other.inside ? inside : distance < other.distance
    }
}

public struct TimelineLayout: Equatable, Sendable {
    public enum Edge: Equatable, Sendable {
        case start
        case end
    }

    public enum Target: Equatable, Sendable {
        case edge(segment: Int, Edge)
        case body(segment: Int)
        /// A position in `cuts`.
        case cut(Int)
        case outside
    }

    public var segments: [TimeRange]
    /// The length of the source.
    public var duration: Time
    public var pointsPerSecond: Double
    /// The source time drawn at `originX`.
    public var originTime: Time
    public var originX: Double

    public init(segments: [TimeRange], duration: Time, pointsPerSecond: Double, originTime: Time = .zero, originX: Double) {
        self.segments = segments
        self.duration = duration
        self.pointsPerSecond = pointsPerSecond
        self.originTime = originTime
        self.originX = originX
    }

    /// The layout in which the whole source exactly fills `width`, less `inset` at each end.
    public static func fitting(_ segments: [TimeRange], duration: Time, width: Double, inset: Double) -> TimelineLayout {
        let points = width - 2 * inset
        let scale = duration.seconds > 0 && points > 0 ? points / duration.seconds : 0
        return TimelineLayout(segments: segments, duration: duration, pointsPerSecond: scale, originX: inset)
    }

    /// This layout at another scale, placed so that `time` is drawn at `x`.
    /// Used to magnify the timeline around an edge without moving the edge under the pointer.
    public func zoomed(to pointsPerSecond: Double, keeping time: Time, atX x: Double) -> TimelineLayout {
        guard pointsPerSecond > 0 else { return self }
        var zoomed = self
        zoomed.pointsPerSecond = pointsPerSecond
        zoomed.originTime = Time(seconds: time.seconds - (x - originX) / pointsPerSecond)
        return zoomed
    }

    public var cuts: [TimeRange] {
        MutoCore.cuts(around: segments, in: duration)
    }

    public func x(for time: Time) -> Double {
        originX + (time.seconds - originTime.seconds) * pointsPerSecond
    }

    /// The source time at `x`, no earlier than the start of the source and no later than its end.
    public func time(atX x: Double) -> Time {
        guard pointsPerSecond > 0 else { return .zero }
        return min(max(Time(seconds: originTime.seconds + (x - originX) / pointsPerSecond), .zero), duration)
    }

    /// The time an edge at `time` reaches when dragged `points` along the timeline.
    public func time(_ time: Time, movedBy points: Double) -> Time {
        guard pointsPerSecond > 0 else { return time }
        return Time(seconds: time.seconds + points / pointsPerSecond)
    }

    public func span(of range: TimeRange) -> ClosedRange<Double> {
        x(for: range.start)...max(x(for: range.start), x(for: range.end))
    }

    public func span(ofSegment index: Int) -> ClosedRange<Double> {
        span(of: segments[index])
    }

    /// The room beside an edge of a segment, up to the next segment or the end of the source.
    private func room(besideSegment index: Int, _ edge: Edge) -> Double {
        let span = span(ofSegment: index)
        switch edge {
        case .start:
            return span.lowerBound - (index > 0 ? self.span(ofSegment: index - 1).upperBound : x(for: .zero))
        case .end:
            return (index < segments.count - 1 ? self.span(ofSegment: index + 1).lowerBound : x(for: duration)) - span.upperBound
        }
    }

    /// The grabber at an edge of a segment, `width` wide and inside the segment. A segment narrower than three
    /// grabbers has its grabber outside the edge where there is room for two grabbers beside it; without that
    /// room the grabber stays inside and takes a third of the segment.
    public func grabber(ofSegment index: Int, _ edge: Edge, width: Double) -> ClosedRange<Double> {
        Self.grabber(on: span(ofSegment: index), edge, width: width, room: room(besideSegment: index, edge))
    }

    /// The grabber at an edge of a span that has `room` beside that edge.
    static func grabber(on span: ClosedRange<Double>, _ edge: Edge, width: Double, room: Double) -> ClosedRange<Double> {
        let length = span.upperBound - span.lowerBound
        if length < 3 * width, room >= 2 * width {
            return edge == .start ? span.lowerBound - width...span.lowerBound : span.upperBound...span.upperBound + width
        }
        let inner = min(width, length / 3)
        return edge == .start ? span.lowerBound...span.lowerBound + inner : span.upperBound - inner...span.upperBound
    }

    /// What a pointer at `x` would act on. A segment's edge is grabbed anywhere on its grabber, `grabDistance` wide.
    /// It is also grabbed from just outside the segment, unless the position belongs to a neighbor's edge.
    public func target(atX x: Double, grabDistance: Double) -> Target {
        var nearest: EdgeHit?
        var body: Target = .outside
        for index in segments.indices {
            let span = span(ofSegment: index)
            let inside = span.contains(x)
            for (edge, position) in [(Edge.start, span.lowerBound), (Edge.end, span.upperBound)] {
                let hit = EdgeHit(target: .edge(segment: index, edge), distance: abs(x - position), inside: inside)
                let reached = grabber(ofSegment: index, edge, width: grabDistance).contains(x) || (!inside && hit.distance <= grabDistance / 2)
                if reached, nearest.map({ hit.beats($0) }) ?? true { nearest = hit }
            }
            if inside { body = .body(segment: index) }
        }
        if let nearest { return nearest.target }
        if case .outside = body, let cut = cuts.firstIndex(where: { span(of: $0).contains(x) }) { return .cut(cut) }
        return body
    }
}
