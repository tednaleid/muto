// ABOUTME: Tests for what the timeline draws over its segments: thumbnail tiles and ruler ticks.
// ABOUTME: Both sit on a grid in source time, so they stay put while a segment's edge is dragged.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

@Suite("Timeline thumbnail tiles")
struct TimelineTileTests {
    /// 50 points per second, so a 100 point tile covers 2 seconds.
    private let layout = TimelineLayout(segments: [range(0, 4), range(6, 10)], pointsPerSecond: 50, originX: 10, gap: 4)

    @Test("tiles cover each segment, one per cell of a grid in source time")
    func tiles() {
        #expect(layout.thumbnailTiles(width: 100, visible: 0...500) == [
            ThumbnailTile(segment: 0, time: Time(seconds: 0), x: 10),
            ThumbnailTile(segment: 0, time: Time(seconds: 2), x: 110),
            ThumbnailTile(segment: 1, time: Time(seconds: 6), x: 214),
            ThumbnailTile(segment: 1, time: Time(seconds: 8), x: 314)
        ])
    }

    @Test("a segment that starts inside a cell begins with that cell's tile, placed before the segment's start")
    func offGrid() {
        let trimmed = TimelineLayout(segments: [range(3, 5)], pointsPerSecond: 50, originX: 10, gap: 4)
        #expect(trimmed.thumbnailTiles(width: 100, visible: 0...500) == [
            ThumbnailTile(segment: 0, time: Time(seconds: 2), x: -40),
            ThumbnailTile(segment: 0, time: Time(seconds: 4), x: 60)
        ])
    }

    @Test("moving an edge changes which tiles show, and no tile's time")
    func stableUnderTrimming() {
        let before = TimelineLayout(segments: [range(0, 10)], pointsPerSecond: 50, originX: 10, gap: 4)
        let after = TimelineLayout(segments: [range(1.3, 10)], pointsPerSecond: 50, originX: 10, gap: 4)
        let times = { (layout: TimelineLayout) in layout.thumbnailTiles(width: 100, visible: -1000...1000).map(\.time) }
        #expect(times(after) == times(before))
    }

    @Test("a small change of scale shows the same frames, so resizing the timeline reuses its thumbnails")
    func stableUnderRescaling() {
        let times = { (pointsPerSecond: Double) in
            TimelineLayout(segments: [range(0, 10)], pointsPerSecond: pointsPerSecond, originX: 10, gap: 4)
                .thumbnailTiles(width: 100, visible: -1000...1000).map(\.time)
        }
        let whole = [0, 2, 4, 6, 8].map { Time(seconds: $0) }
        #expect(times(50) == whole)
        #expect(times(48) == whole)
        // At 40 points per second a tile covers 2.5 seconds, so four tiles cover the segment.
        #expect(times(40) == Array(whole.prefix(4)))
    }

    @Test("only tiles that reach into the visible range are listed")
    func visibleOnly() {
        #expect(layout.thumbnailTiles(width: 100, visible: 150...250).map(\.x) == [110, 214])
    }

    @Test("a layout with no scale, or a tile with no width, has no tiles")
    func degenerate() {
        let unscaled = TimelineLayout(segments: [range(0, 4)], pointsPerSecond: 0, originX: 10, gap: 4)
        #expect(unscaled.thumbnailTiles(width: 100, visible: 0...500).isEmpty)
        #expect(layout.thumbnailTiles(width: 0, visible: 0...500).isEmpty)
    }
}

@Suite("Timeline ruler ticks")
struct TimelineRulerTests {
    @Test("ticks fall on round source times, at least the minimum spacing apart")
    func ticks() {
        let layout = TimelineLayout(segments: [range(0, 10)], pointsPerSecond: 50, originX: 10, gap: 4)
        let ticks = layout.rulerTicks(minimumSpacing: 60)
        #expect(ticks.map(\.time.seconds) == [0, 2, 4, 6, 8])
        #expect(ticks.map(\.x) == [10, 110, 210, 310, 410])
    }

    @Test("across a cut the labels stay source times")
    func acrossACut() {
        let layout = TimelineLayout(segments: [range(0, 4), range(6, 10)], pointsPerSecond: 50, originX: 10, gap: 4)
        let ticks = layout.rulerTicks(minimumSpacing: 60)
        #expect(ticks.map(\.time.seconds) == [0, 2, 6, 8])
        #expect(ticks.map(\.x) == [10, 110, 214, 314])
    }

    @Test("a time where two segments touch is ticked once")
    func touching() {
        let layout = TimelineLayout(segments: [range(0, 4), range(4, 8)], pointsPerSecond: 50, originX: 10, gap: 4)
        #expect(layout.rulerTicks(minimumSpacing: 60).map(\.time.seconds) == [0, 2, 4, 6])
    }

    @Test("a long source is ticked in minutes, a short one in fractions of a second", arguments: [
        (2.0, 30.0), (0.5, 120.0), (600.0, 0.1)
    ])
    func intervals(pointsPerSecond: Double, expectedInterval: Double) {
        let layout = TimelineLayout(segments: [range(0, 10_000)], pointsPerSecond: pointsPerSecond, originX: 0, gap: 4)
        let ticks = layout.rulerTicks(minimumSpacing: 60)
        #expect(abs(ticks[1].time.seconds - ticks[0].time.seconds - expectedInterval) < 1e-9)
    }

    @Test("a layout with no scale has no ticks")
    func degenerate() {
        let layout = TimelineLayout(segments: [range(0, 10)], pointsPerSecond: 0, originX: 10, gap: 4)
        #expect(layout.rulerTicks(minimumSpacing: 60).isEmpty)
    }
}
