// ABOUTME: What the timeline draws over its segments: thumbnail tiles and ruler ticks.
// ABOUTME: Both sit on a grid in source time, so they stay put while a segment's edge is dragged.

import Foundation

public struct ThumbnailTile: Equatable, Sendable {
    public var segment: Int
    /// The source time of the frame to show. It is a whole multiple of a power of two seconds at or before
    /// the tile's own time, so a small change of scale shows the same frames.
    public var time: Time
    /// The tile's left edge. It may lie before its segment's start; the view clips each tile to its segment.
    public var x: Double

    public init(segment: Int, time: Time, x: Double) {
        self.segment = segment
        self.time = time
        self.x = x
    }
}

public struct RulerTick: Equatable, Sendable {
    public var time: Time
    public var x: Double
}

/// Tick intervals in seconds, each a round number to read.
private let rulerIntervals: [Double] = [
    0.1, 0.2, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600
]

extension TimelineLayout {
    /// The whole multiples of `interval` in each segment, start included and end excluded.
    private func gridTimes(every interval: Double, in segment: TimeRange) -> [Time] {
        guard interval > 0 else { return [] }
        let first = Int((segment.start.seconds / interval).rounded(.up))
        return (first...).lazy
            .map { Time(seconds: Double($0) * interval) }
            .prefix { $0 < segment.end }
            .map { $0 }
    }

    /// Tiles `width` points wide that cover every segment and reach into `visible`.
    public func thumbnailTiles(width: Double, visible: ClosedRange<Double>) -> [ThumbnailTile] {
        guard pointsPerSecond > 0, width > 0 else { return [] }
        let interval = width / pointsPerSecond
        let step = pow(2, log2(interval).rounded(.down))
        var tiles: [ThumbnailTile] = []
        for (index, segment) in segments.enumerated() {
            let start = span(ofSegment: index).lowerBound
            let cellStart = Time(seconds: (segment.start.seconds / interval).rounded(.down) * interval)
            let times = (cellStart < segment.start ? [cellStart] : []) + gridTimes(every: interval, in: segment)
            for time in times {
                let x = start + (time.seconds - segment.start.seconds) * pointsPerSecond
                if x + width >= visible.lowerBound, x <= visible.upperBound {
                    let shown = Time(seconds: (time.seconds / step).rounded(.down) * step)
                    tiles.append(ThumbnailTile(segment: index, time: shown, x: x))
                }
            }
        }
        return tiles
    }

    /// Ticks on round source times, no closer together than `minimumSpacing` points.
    public func rulerTicks(minimumSpacing: Double) -> [RulerTick] {
        guard pointsPerSecond > 0 else { return [] }
        let interval = rulerIntervals.first { $0 * pointsPerSecond >= minimumSpacing } ?? rulerIntervals[rulerIntervals.count - 1]
        var ticks: [RulerTick] = []
        for (index, segment) in segments.enumerated() {
            let start = span(ofSegment: index).lowerBound
            for time in gridTimes(every: interval, in: segment) {
                ticks.append(RulerTick(time: time, x: start + (time.seconds - segment.start.seconds) * pointsPerSecond))
            }
        }
        return ticks
    }
}
