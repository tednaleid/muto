// ABOUTME: What the timeline draws along the source: thumbnail tiles and ruler ticks.
// ABOUTME: Both sit on a grid in source time, so they stay put while a segment's edge is dragged.

import Foundation

public struct ThumbnailTile: Equatable, Sendable {
    /// The source time of the frame to show. It is a whole multiple of a power of two seconds at or before
    /// the tile's own time, so a small change of scale shows the same frames.
    public var time: Time
    /// The tile's left edge.
    public var x: Double

    public init(time: Time, x: Double) {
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
    /// The whole multiples of `interval` in the part of the source drawn between two positions.
    /// With `leading`, the multiple at or before the first drawn time is included, so the cell it starts is covered.
    private func gridTimes(every interval: Double, visible: ClosedRange<Double>, leading: Bool) -> [Time] {
        guard interval > 0, pointsPerSecond > 0 else { return [] }
        let start = time(atX: visible.lowerBound).seconds
        let end = time(atX: visible.upperBound).seconds
        guard end > start else { return [] }
        let first = Int((start / interval).rounded(leading ? .down : .up))
        return (first...).lazy
            .map { Time(seconds: Double($0) * interval) }
            .prefix { $0.seconds < end }
            .map { $0 }
    }

    /// Tiles `width` points wide on a grid in source time, covering the part of the source drawn in `visible`.
    public func thumbnailTiles(width: Double, visible: ClosedRange<Double>) -> [ThumbnailTile] {
        guard pointsPerSecond > 0, width > 0 else { return [] }
        let interval = width / pointsPerSecond
        let step = pow(2, log2(interval).rounded(.down))
        return gridTimes(every: interval, visible: visible, leading: true).map { time in
            ThumbnailTile(time: Time(seconds: (time.seconds / step).rounded(.down) * step), x: x(for: time))
        }
    }

    /// Ticks on round source times in `visible`, no closer together than `minimumSpacing` points.
    public func rulerTicks(minimumSpacing: Double, visible: ClosedRange<Double>) -> [RulerTick] {
        guard pointsPerSecond > 0 else { return [] }
        let interval = rulerIntervals.first { $0 * pointsPerSecond >= minimumSpacing } ?? rulerIntervals[rulerIntervals.count - 1]
        return gridTimes(every: interval, visible: visible, leading: false).map { RulerTick(time: $0, x: x(for: $0)) }
    }
}
