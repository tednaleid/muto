// ABOUTME: Tests for the bars on the caption and zoom tracks: where their ends are grabbed and what a pointer position acts on.
// ABOUTME: The layouts are 1000 points wide, so that a position is easy to work out from a time.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

/// The bars over a source of `seconds`, 1000 points wide and starting at x 0.
private func bars(_ ranges: [TimeRange], seconds: Double) -> TrackBars {
    TrackBars(ranges, layout: .fitting([], duration: Time(seconds: seconds), width: 1000, inset: 0))
}

@Suite("Track bars")
struct TrackBarsTests {
    @Test("a wide bar is grabbed by its ends from inside, and moved by the rest")
    func wide() {
        let bars = bars([range(2, 4)], seconds: 10)
        func part(_ x: Double) -> TrackBars.Part? { bars.target(atX: x, selected: nil, grabDistance: 5)?.part }
        #expect([199, 202, 206, 300, 394, 398, 401].map(part) == [nil, .edge(.start), .body, .body, .body, .edge(.end), nil])
    }

    @Test("a bar too narrow for its grabbers has them beside it, and all of it moves it")
    func narrow() {
        // Two seconds of 400 are 5 points: 250 to 255.
        let bars = bars([range(100, 102)], seconds: 400)
        func part(_ x: Double) -> TrackBars.Part? { bars.target(atX: x, selected: 0, grabDistance: 5)?.part }
        #expect([244, 246, 249, 252, 256, 259, 261].map(part) == [nil, .edge(.start), .edge(.start), .body, .edge(.end), .edge(.end), nil])
    }

    @Test("a narrow bar with no room beside it is grabbed by its outer thirds, and leaves its neighbors to be selected")
    func crowded() {
        // Bars of 9 points that touch: 0 to 9, 9 to 18, 18 to 27.
        let bars = bars([range(0, 9), range(9, 18), range(18, 27)], seconds: 1000)
        func target(_ x: Double) -> TrackBars.Target? { bars.target(atX: x, selected: 1, grabDistance: 5) }
        #expect(target(10) == .init(index: 1, part: .edge(.start)))
        #expect(target(13.5) == .init(index: 1, part: .body))
        #expect(target(17) == .init(index: 1, part: .edge(.end)))
        #expect(target(4.5) == .init(index: 0, part: .body))
        #expect(target(22.5) == .init(index: 2, part: .body))
        // The last has room on one side only, and the first has the start of the source beside it.
        #expect(target(30) == .init(index: 2, part: .edge(.end)))
        #expect(target(1) == .init(index: 0, part: .edge(.start)))
    }

    @Test("where bars overlap, the selected one is acted on, or else the one drawn last")
    func overlapping() {
        let bars = bars([range(1, 6), range(3, 8)], seconds: 10)
        #expect(bars.target(atX: 450, selected: 0, grabDistance: 5) == .init(index: 0, part: .body))
        #expect(bars.target(atX: 450, selected: nil, grabDistance: 5) == .init(index: 1, part: .body))
        #expect(bars.target(atX: 450, selected: 7, grabDistance: 5) == .init(index: 1, part: .body))
    }

    @Test("a bar for the shortest of ranges can still be seen")
    func shortest() {
        #expect(bars([range(100, 100.1)], seconds: 1000).span(of: 0) == 100...103)
    }

    @Test("thousands of bars, as word captions make, are laid out at once", .timeLimit(.minutes(1)))
    func many() {
        let words = (0..<5000).map { range(Double($0), Double($0) + 0.5) }
        let started = ContinuousClock.now
        let bars = bars(words, seconds: 5000)
        for index in words.indices { _ = bars.grabber(of: index, .end, width: 5) }
        #expect(ContinuousClock.now - started < .milliseconds(500))
    }
}
