// ABOUTME: The bars on a track over the timeline, one for each caption or zoom region, and what a pointer position on them acts on.
// ABOUTME: A bar's ends are grabbed as a segment's edges are, so one too narrow to hold its grabbers has them beside it.

public struct TrackBars: Sendable {
    public enum Part: Equatable, Sendable {
        case edge(TimelineLayout.Edge)
        case body
    }

    public struct Target: Equatable, Sendable {
        public var index: Int
        public var part: Part

        public init(index: Int, part: Part) {
            self.index = index
            self.part = part
        }
    }

    private let ranges: [TimeRange]
    private let layout: TimelineLayout
    /// The bars by where they start, each with the furthest end among it and those before it.
    private var byStart: [(start: Double, furthestEnd: Double)] = []
    /// The bars by where they end, each with the earliest start among it and those after it.
    /// A video can have thousands of captions, one for each word, so a bar is not compared with every other.
    private var byEnd: [(end: Double, earliestStart: Double)] = []
    /// However short its range, a bar is wide enough to be seen.
    private static let narrowest = 3.0

    public init(_ ranges: [TimeRange], layout: TimelineLayout) {
        self.ranges = ranges
        self.layout = layout
        let spans = ranges.indices.map(span(of:))
        for span in spans.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            byStart.append((span.lowerBound, max(span.upperBound, byStart.last?.furthestEnd ?? -.infinity)))
        }
        for span in spans.sorted(by: { $0.upperBound > $1.upperBound }) {
            byEnd.append((span.upperBound, min(span.lowerBound, byEnd.last?.earliestStart ?? .infinity)))
        }
        byEnd.reverse()
    }

    public func span(of index: Int) -> ClosedRange<Double> {
        let span = layout.span(of: ranges[index])
        return span.lowerBound...max(span.upperBound, span.lowerBound + Self.narrowest)
    }

    public func grabber(of index: Int, _ edge: TimelineLayout.Edge, width: Double) -> ClosedRange<Double> {
        TimelineLayout.grabber(on: span(of: index), edge, width: width, room: room(beside: index, edge))
    }

    /// What a pointer at `x` would act on. Where bars overlap it is the selected one, or else the one drawn last.
    public func target(atX x: Double, selected: Int?, grabDistance: Double) -> Target? {
        let first = selected.flatMap { ranges.indices.contains($0) ? $0 : nil }
        for index in [first].compactMap({ $0 }) + ranges.indices.reversed() {
            for edge in [TimelineLayout.Edge.start, .end] where grabber(of: index, edge, width: grabDistance).contains(x) {
                return Target(index: index, part: .edge(edge))
            }
            if span(of: index).contains(x) { return Target(index: index, part: .body) }
        }
        return nil
    }

    /// The room beside an edge of a bar, up to the nearest bar that reaches past that edge, or the end of the source.
    private func room(beside index: Int, _ edge: TimelineLayout.Edge) -> Double {
        let span = span(of: index)
        switch edge {
        case .start:
            let before = byStart.firstIndex(ofSorted: { $0.start >= span.lowerBound })
            let nearest = before > 0 ? byStart[before - 1].furthestEnd : -.infinity
            return max(0, span.lowerBound - max(nearest, layout.x(for: .zero)))
        case .end:
            let after = byEnd.firstIndex(ofSorted: { $0.end > span.upperBound })
            let nearest = after < byEnd.count ? byEnd[after].earliestStart : .infinity
            return max(0, min(nearest, layout.x(for: layout.duration)) - span.upperBound)
        }
    }
}

private extension Array {
    /// The index of the first element that `belongs`, in an array where every element after that one does too.
    func firstIndex(ofSorted belongs: (Element) -> Bool) -> Int {
        var (low, high) = (0, count)
        while low < high {
            let middle = (low + high) / 2
            if belongs(self[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }
}
