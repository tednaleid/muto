// ABOUTME: Tests for the timeline's layout: source time on a straight line, with segments and cuts as spans on it.
// ABOUTME: Covers fitting the whole source, magnifying around a time, and what a pointer position acts on.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

private let tenSeconds = Time(seconds: 10)

@Suite("Cuts")
struct CutsTests {
    @Test("a cut is each removed range: before the first segment, between segments, after the last")
    func all() {
        #expect(cuts(around: [range(1, 3), range(5, 8)], in: tenSeconds) == [range(0, 1), range(3, 5), range(8, 10)])
    }

    @Test("segments that touch, or reach the ends of the source, leave no cut there")
    func touching() {
        #expect(cuts(around: [range(0, 4), range(4, 10)], in: tenSeconds).isEmpty)
    }
}

@Suite("Timeline layout")
struct TimelineLayoutTests {
    /// 10 seconds over 500 points, starting at x 10. Segments 1 to 4 and 4 to 6 touch; 8 to 10 stands apart.
    private let layout = TimelineLayout.fitting(
        [range(1, 4), range(4, 6), range(8, 10)], duration: tenSeconds, width: 520, inset: 10
    )

    @Test("the whole source fills the width whatever is kept")
    func fitting() {
        #expect(layout.pointsPerSecond == 50)
        #expect(layout.x(for: .zero) == 10)
        #expect(layout.x(for: tenSeconds) == 510)
        #expect(layout.span(ofSegment: 0) == 60...210)
        #expect(layout.span(ofSegment: 2) == 410...510)
    }

    @Test("a position maps back to its source time, and stays inside the source")
    func timeAtX() {
        #expect(layout.time(atX: 260) == Time(seconds: 5))
        #expect(layout.time(atX: 335) == Time(seconds: 6.5))
        #expect(layout.time(atX: -40) == .zero)
        #expect(layout.time(atX: 900) == tenSeconds)
    }

    @Test("a source with no length, or no room, has no scale")
    func degenerate() {
        let empty = TimelineLayout.fitting([], duration: .zero, width: 520, inset: 10)
        #expect(empty.pointsPerSecond == 0)
        #expect(empty.time(atX: 100) == .zero)
        #expect(TimelineLayout.fitting([range(0, 10)], duration: tenSeconds, width: 10, inset: 10).pointsPerSecond == 0)
    }

    @Test("magnifying keeps the chosen time where it was drawn")
    func zoomed() {
        let zoomed = layout.zoomed(to: 400, keeping: Time(seconds: 4), atX: 210)
        #expect(zoomed.pointsPerSecond == 400)
        #expect(zoomed.x(for: Time(seconds: 4)) == 210)
        #expect(zoomed.x(for: Time(seconds: 4.5)) == 410)
        #expect(zoomed.time(atX: 10) == Time(seconds: 3.5))
    }

    @Test("an edge moved by a number of points moves by that much time at the layout's scale")
    func movedBy() {
        #expect(layout.time(Time(seconds: 4), movedBy: -25) == Time(seconds: 3.5))
    }

    @Test("inside a segment near its edge the target is that edge; further in, the segment's body")
    func edgesAndBodies() {
        #expect(layout.target(atX: 62, grabDistance: 10) == .edge(segment: 0, .start))
        #expect(layout.target(atX: 130, grabDistance: 10) == .body(segment: 0))
        #expect(layout.target(atX: 505, grabDistance: 10) == .edge(segment: 2, .end))
    }

    @Test("where two segments touch, each side of the split is its own segment's edge")
    func splitSides() {
        #expect(layout.target(atX: 207, grabDistance: 10) == .edge(segment: 0, .end))
        #expect(layout.target(atX: 213, grabDistance: 10) == .edge(segment: 1, .start))
    }

    @Test("an edge beside a cut can also be grabbed from just outside its segment")
    func outsideReach() {
        #expect(layout.target(atX: 57, grabDistance: 10) == .edge(segment: 0, .start))
        #expect(layout.target(atX: 313, grabDistance: 10) == .edge(segment: 1, .end))
    }

    @Test("a position in a cut, away from any edge, is that cut")
    func cut() {
        #expect(layout.target(atX: 30, grabDistance: 10) == .cut(0))
        #expect(layout.target(atX: 360, grabDistance: 10) == .cut(1))
    }

    @Test("a narrow segment between segments that touch it keeps a body between its edges")
    func narrow() {
        let narrow = TimelineLayout.fitting([range(0, 5), range(5, 5.3), range(5.3, 10)], duration: tenSeconds, width: 520, inset: 10)
        #expect(narrow.target(atX: 261, grabDistance: 10) == .edge(segment: 1, .start))
        #expect(narrow.target(atX: 267.5, grabDistance: 10) == .body(segment: 1))
        #expect(narrow.target(atX: 274, grabDistance: 10) == .edge(segment: 1, .end))
    }

    @Test("a wide segment has its grabbers inside it")
    func grabbersInside() {
        #expect(layout.grabber(ofSegment: 0, .start, width: 10) == 60...70)
        #expect(layout.grabber(ofSegment: 0, .end, width: 10) == 200...210)
    }

    @Test("a narrow segment beside cuts has its grabbers outside it, and all of the segment is its body")
    func grabbersOutside() {
        let narrow = TimelineLayout.fitting([range(5, 5.3)], duration: tenSeconds, width: 520, inset: 10)
        #expect(narrow.grabber(ofSegment: 0, .start, width: 10) == 250...260)
        #expect(narrow.grabber(ofSegment: 0, .end, width: 10) == 275...285)
        #expect(narrow.target(atX: 252, grabDistance: 10) == .edge(segment: 0, .start))
        #expect(narrow.target(atX: 261, grabDistance: 10) == .body(segment: 0))
        #expect(narrow.target(atX: 274, grabDistance: 10) == .body(segment: 0))
        #expect(narrow.target(atX: 283, grabDistance: 10) == .edge(segment: 0, .end))
        #expect(narrow.target(atX: 240, grabDistance: 10) == .cut(0))
    }

    @Test("a narrow segment's grabber stays inside it where there is no room for two grabbers beside it")
    func grabbersWithoutRoom() {
        // 0 to 0.3 starts at the start of the source; the cut from 0.3 to 0.6 is 15 points wide.
        let crowded = TimelineLayout.fitting([range(0, 0.3), range(0.6, 0.9)], duration: tenSeconds, width: 520, inset: 10)
        #expect(crowded.grabber(ofSegment: 0, .start, width: 10) == 10...15)
        #expect(crowded.grabber(ofSegment: 0, .end, width: 10) == 20...25)
        #expect(crowded.grabber(ofSegment: 1, .start, width: 10) == 40...45)
        #expect(crowded.grabber(ofSegment: 1, .end, width: 10) == 55...65)
    }

    @Test("a position outside the source is outside")
    func outside() {
        #expect(layout.target(atX: 2, grabDistance: 10) == .outside)
        let kept = TimelineLayout.fitting([range(0, 10)], duration: tenSeconds, width: 520, inset: 10)
        #expect(kept.target(atX: 518, grabDistance: 10) == .outside)
    }
}
