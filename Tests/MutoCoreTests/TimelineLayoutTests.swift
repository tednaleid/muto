// ABOUTME: Tests for the timeline's layout: segments drawn end to end with a gap at each cut.
// ABOUTME: Covers positions, hit testing, and holding the scale still while an edge is dragged.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

@Suite("Timeline layout")
struct TimelineLayoutTests {
    /// Keeps 0 to 4 and 6 to 10 of the source: 8 seconds in 400 points, after 10 points of inset and a 4 point gap.
    private let layout = TimelineLayout.fitting([range(0, 4), range(6, 10)], width: 424, inset: 10, gap: 4)

    @Test("the segments fill the width between the insets, with a gap between them")
    func fitting() {
        #expect(layout.pointsPerSecond == 50)
        #expect(layout.span(ofSegment: 0) == 10...210)
        #expect(layout.span(ofSegment: 1) == 214...414)
    }

    @Test("one segment fills the whole width")
    func single() {
        let single = TimelineLayout.fitting([range(2, 7)], width: 520, inset: 10, gap: 4)
        #expect(single.span(ofSegment: 0) == 10...510)
    }

    @Test("a source time maps to a position inside its segment")
    func positions() {
        #expect(layout.x(for: Time(seconds: 2)) == 110)
        #expect(layout.x(for: Time(seconds: 8)) == 314)
    }

    @Test("a time in a cut maps to the start of the next segment; a time beyond the segments maps to their end")
    func positionsOutside() {
        #expect(layout.x(for: Time(seconds: 5)) == 214)
        #expect(layout.x(for: Time(seconds: 12)) == 414)
        let trimmed = TimelineLayout.fitting([range(2, 7)], width: 520, inset: 10, gap: 4)
        #expect(trimmed.x(for: Time(seconds: 1)) == 10)
    }

    @Test("a position maps back to the source time under it")
    func times() {
        #expect(layout.time(atX: 110) == Time(seconds: 2))
        #expect(layout.time(atX: 314) == Time(seconds: 8))
    }

    @Test("a position in a gap or beyond the segments maps to the nearest kept time after it, or the end")
    func timesOutside() {
        #expect(layout.time(atX: 212) == Time(seconds: 6))
        #expect(layout.time(atX: -50) == .zero)
        #expect(layout.time(atX: 900) == Time(seconds: 10))
    }

    @Test("no segments, or none with any length, map everything to the origin")
    func empty() {
        let empty = TimelineLayout.fitting([], width: 424, inset: 10, gap: 4)
        #expect(empty.x(for: Time(seconds: 3)) == 10)
        #expect(empty.time(atX: 200) == .zero)
        #expect(empty.target(atX: 200, grabDistance: 6) == .outside)
    }

    @Test("a pointer near an edge grabs that edge; elsewhere in a segment it is on the body")
    func targets() {
        #expect(layout.target(atX: 13, grabDistance: 6) == .edge(segment: 0, .start))
        #expect(layout.target(atX: 100, grabDistance: 6) == .body(segment: 0))
        #expect(layout.target(atX: 207, grabDistance: 6) == .edge(segment: 0, .end))
        #expect(layout.target(atX: 300, grabDistance: 6) == .body(segment: 1))
        #expect(layout.target(atX: 418, grabDistance: 6) == .edge(segment: 1, .end))
    }

    @Test("at a cut, the nearer of the two edges is grabbed")
    func targetsAtACut() {
        #expect(layout.target(atX: 211, grabDistance: 6) == .edge(segment: 0, .end))
        #expect(layout.target(atX: 213, grabDistance: 6) == .edge(segment: 1, .start))
    }

    @Test("a pointer far from every segment is outside")
    func outside() {
        #expect(layout.target(atX: 440, grabDistance: 6) == .outside)
    }

    @Test("a narrow segment keeps a body that can be clicked")
    func narrowSegment() {
        let narrow = TimelineLayout(segments: [range(0, 0.18)], pointsPerSecond: 50, originX: 10, gap: 4)
        #expect(narrow.target(atX: 14.5, grabDistance: 6) == .body(segment: 0))
        #expect(narrow.target(atX: 11, grabDistance: 6) == .edge(segment: 0, .start))
        #expect(narrow.target(atX: 18, grabDistance: 6) == .edge(segment: 0, .end))
    }

    @Test("a drag moves an edge by its distance at the layout's scale")
    func dragDistance() {
        #expect(layout.time(Time(seconds: 4), movedBy: 25) == Time(seconds: 4.5))
        #expect(layout.time(Time(seconds: 6), movedBy: -50) == Time(seconds: 5))
    }

    @Test("while an edge is dragged the scale holds and the segment's other edge stays where it was")
    func heldWhileDragging() {
        let endMoved = layout.holding([range(0, 3), range(6, 10)], fixing: .start, ofSegment: 0)
        #expect(endMoved.pointsPerSecond == 50)
        #expect(endMoved.span(ofSegment: 0) == 10...160)
        #expect(endMoved.span(ofSegment: 1) == 164...364)

        let startMoved = layout.holding([range(0, 4), range(7, 10)], fixing: .end, ofSegment: 1)
        #expect(startMoved.span(ofSegment: 1) == 264...414)
        #expect(startMoved.span(ofSegment: 0) == 60...260)
    }
}
