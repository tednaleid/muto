// ABOUTME: Tests for finding the planned frame that a source time falls on.
// ABOUTME: Playback uses this to start from the playhead.

import MutoCore
import Testing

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
