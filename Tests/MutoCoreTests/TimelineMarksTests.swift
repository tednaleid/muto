// ABOUTME: Tests for what the timeline draws over its segments: thumbnail tiles and ruler ticks.
// ABOUTME: Both sit on a grid in source time, so they stay put while a segment's edge is dragged.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

private let tenSeconds = Time(seconds: 10)

private func layout(pointsPerSecond: Double, segments: [TimeRange] = [range(0, 10)]) -> TimelineLayout {
    TimelineLayout(segments: segments, duration: tenSeconds, pointsPerSecond: pointsPerSecond, originX: 10)
}

@Suite("Timeline thumbnail tiles")
struct TimelineTileTests {
    @Test("tiles cover the source, one per cell of a grid in source time")
    func tiles() {
        // 50 points per second, so a 100 point tile covers 2 seconds.
        #expect(layout(pointsPerSecond: 50).thumbnailTiles(width: 100, visible: 0...600) == [
            ThumbnailTile(time: Time(seconds: 0), x: 10),
            ThumbnailTile(time: Time(seconds: 2), x: 110),
            ThumbnailTile(time: Time(seconds: 4), x: 210),
            ThumbnailTile(time: Time(seconds: 6), x: 310),
            ThumbnailTile(time: Time(seconds: 8), x: 410)
        ])
    }

    @Test("the tiles do not depend on which parts are kept")
    func stableUnderTrimming() {
        let whole = layout(pointsPerSecond: 50).thumbnailTiles(width: 100, visible: 0...600)
        let trimmed = layout(pointsPerSecond: 50, segments: [range(1.3, 4), range(6, 9)])
        #expect(trimmed.thumbnailTiles(width: 100, visible: 0...600) == whole)
    }

    @Test("a small change of scale shows the same frames, so resizing the timeline reuses its thumbnails")
    func stableUnderRescaling() {
        let times = { (pointsPerSecond: Double) in
            layout(pointsPerSecond: pointsPerSecond).thumbnailTiles(width: 100, visible: -1000...1000).map(\.time)
        }
        let whole = [0, 2, 4, 6, 8].map { Time(seconds: $0) }
        #expect(times(50) == whole)
        #expect(times(48) == whole)
        // At 40 points per second a tile covers 2.5 seconds, so four tiles cover the source.
        #expect(times(40) == Array(whole.prefix(4)))
    }

    @Test("only the cells drawn in the visible range are listed, starting with the cell the range begins in")
    func visibleOnly() {
        #expect(layout(pointsPerSecond: 50).thumbnailTiles(width: 100, visible: 150...250).map(\.x) == [110, 210])
    }

    @Test("a magnified layout lists the cells around the time it shows")
    func magnified() {
        let zoomed = layout(pointsPerSecond: 50).zoomed(to: 400, keeping: Time(seconds: 4), atX: 210)
        let tiles = zoomed.thumbnailTiles(width: 100, visible: 10...510)
        #expect(tiles.map(\.time.seconds) == [3.5, 3.75, 4, 4.25, 4.5])
        #expect(tiles.map(\.x) == [10, 110, 210, 310, 410])
    }

    @Test("a layout with no scale, or a tile with no width, has no tiles")
    func degenerate() {
        #expect(layout(pointsPerSecond: 0).thumbnailTiles(width: 100, visible: 0...500).isEmpty)
        #expect(layout(pointsPerSecond: 50).thumbnailTiles(width: 0, visible: 0...500).isEmpty)
    }
}

@Suite("Timeline ruler ticks")
struct TimelineRulerTests {
    @Test("ticks fall on round source times, at least the minimum spacing apart")
    func ticks() {
        let ticks = layout(pointsPerSecond: 50).rulerTicks(minimumSpacing: 60, visible: 0...600)
        #expect(ticks.map(\.time.seconds) == [0, 2, 4, 6, 8])
        #expect(ticks.map(\.x) == [10, 110, 210, 310, 410])
    }

    @Test("ticks run through cuts, because the whole source is drawn")
    func acrossACut() {
        let cut = layout(pointsPerSecond: 50, segments: [range(0, 4), range(6, 10)])
        #expect(cut.rulerTicks(minimumSpacing: 60, visible: 0...600).map(\.time.seconds) == [0, 2, 4, 6, 8])
    }

    @Test("only the ticks in the visible range are listed")
    func visibleOnly() {
        #expect(layout(pointsPerSecond: 50).rulerTicks(minimumSpacing: 60, visible: 150...350).map(\.time.seconds) == [4, 6])
    }

    @Test("a long source is ticked in minutes, a short one in fractions of a second", arguments: [
        (2.0, 30.0), (0.5, 120.0), (600.0, 0.1)
    ])
    func intervals(pointsPerSecond: Double, expectedInterval: Double) {
        let long = TimelineLayout(segments: [range(0, 10_000)], duration: Time(seconds: 10_000), pointsPerSecond: pointsPerSecond, originX: 0)
        let ticks = long.rulerTicks(minimumSpacing: 60, visible: 0...100_000)
        #expect(abs(ticks[1].time.seconds - ticks[0].time.seconds - expectedInterval) < 1e-9)
    }

    @Test("a layout with no scale has no ticks")
    func degenerate() {
        #expect(layout(pointsPerSecond: 0).rulerTicks(minimumSpacing: 60, visible: 0...600).isEmpty)
    }
}
