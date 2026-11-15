// ABOUTME: Tests for the timeline's mapping between source time and horizontal position.
// ABOUTME: Also covers which part of the timeline a pointer position grabs.

import MutoCore
import Testing

@Suite("Timeline geometry")
struct TimelineGeometryTests {
    private let geometry = TimelineGeometry(duration: Time(seconds: 10), width: 520, inset: 10)

    @Test("the source spans the width between the insets")
    func positions() {
        #expect(geometry.x(for: .zero) == 10)
        #expect(geometry.x(for: Time(seconds: 5)) == 260)
        #expect(geometry.x(for: Time(seconds: 10)) == 510)
    }

    @Test("a position maps back to a source time, clamped to the source")
    func times() {
        #expect(geometry.time(atX: 260) == Time(seconds: 5))
        #expect(geometry.time(atX: -40) == .zero)
        #expect(geometry.time(atX: 900) == Time(seconds: 10))
    }

    @Test("a source with no duration maps everything to its start")
    func emptySource() {
        let empty = TimelineGeometry(duration: .zero, width: 520, inset: 10)
        #expect(empty.x(for: Time(seconds: 3)) == 10)
        #expect(empty.time(atX: 300) == .zero)
    }

    @Test("a pointer near a trim handle grabs it; anywhere else it moves the playhead")
    func targets() {
        let start = Time(seconds: 2)
        let end = Time(seconds: 8)
        #expect(geometry.target(atX: 112, trimStart: start, trimEnd: end, grabDistance: 6) == .trimStart)
        #expect(geometry.target(atX: 407, trimStart: start, trimEnd: end, grabDistance: 6) == .trimEnd)
        #expect(geometry.target(atX: 260, trimStart: start, trimEnd: end, grabDistance: 6) == .playhead)
    }

    @Test("when both handles are within reach, the nearer one is grabbed")
    func nearerHandle() {
        let start = Time(seconds: 5)
        let end = Time(seconds: 5.1)
        #expect(geometry.target(atX: 259, trimStart: start, trimEnd: end, grabDistance: 10) == .trimStart)
        #expect(geometry.target(atX: 266, trimStart: start, trimEnd: end, grabDistance: 10) == .trimEnd)
    }
}

@Suite("Render plan lookup")
struct RenderPlanLookupTests {
    private let plan = RenderPlan(outputSize: PixelSize(width: 2, height: 2), loopsForever: true, frames: [
        PlannedFrame(sourceTime: Time(seconds: 1), delay: Time(seconds: 0.5)),
        PlannedFrame(sourceTime: Time(seconds: 1.5), delay: Time(seconds: 0.5)),
        PlannedFrame(sourceTime: Time(seconds: 6), delay: Time(seconds: 0.5))
    ])

    @Test("a source time finds the last planned frame at or before it")
    func lookup() {
        #expect(plan.frameIndex(forSourceTime: Time(seconds: 1.7)) == 1)
        #expect(plan.frameIndex(forSourceTime: Time(seconds: 6)) == 2)
        #expect(plan.frameIndex(forSourceTime: Time(seconds: 99)) == 2)
    }

    @Test("a source time before the first frame finds the first frame")
    func beforeStart() {
        #expect(plan.frameIndex(forSourceTime: .zero) == 0)
    }
}
