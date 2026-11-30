// ABOUTME: Tests for the shuttle keys: the speed and direction of playback after J, K or L is pressed.
// ABOUTME: Also covers which frame is on show when a plan is played backward.

import MutoCore
import Testing

private func plan(delays: [Double], loops: Bool = true) -> RenderPlan {
    RenderPlan(
        outputSize: PixelSize(width: 8, height: 8), loopsForever: loops,
        frames: delays.enumerated().map { PlannedFrame(sourceTime: Time(seconds: Double($0.offset)), delay: Time(seconds: $0.element)) }
    )
}

@Suite("Shuttle")
struct ShuttleTests {
    @Test("forward plays at normal speed, and each further press doubles the speed up to four times")
    func forward() {
        #expect(shuttleRate(from: 0, pressing: .forward) == 1)
        #expect(shuttleRate(from: 1, pressing: .forward) == 2)
        #expect(shuttleRate(from: 2, pressing: .forward) == 4)
        #expect(shuttleRate(from: 4, pressing: .forward) == 4)
    }

    @Test("backward plays backward at normal speed, and each further press doubles the speed up to four times")
    func backward() {
        #expect(shuttleRate(from: 0, pressing: .backward) == -1)
        #expect(shuttleRate(from: -1, pressing: .backward) == -2)
        #expect(shuttleRate(from: -2, pressing: .backward) == -4)
        #expect(shuttleRate(from: -4, pressing: .backward) == -4)
    }

    @Test("the other direction starts at normal speed, and pause stops either or plays forward when nothing plays")
    func turnAndPause() {
        #expect(shuttleRate(from: 4, pressing: .backward) == -1)
        #expect(shuttleRate(from: -2, pressing: .forward) == 1)
        #expect(shuttleRate(from: 4, pressing: .pause) == 0)
        #expect(shuttleRate(from: -1, pressing: .pause) == 0)
        #expect(shuttleRate(from: 0, pressing: .pause) == 1)
    }

    @Test("played backward, a frame is on show from the next one's start back to its own")
    func backwardFrame() {
        let schedule = PlaybackSchedule(plan(delays: [0.1, 0.2, 0.1]))
        #expect(schedule.frame(from: 2, back: 0) == 2)
        #expect(schedule.frame(from: 2, back: 0.01) == 1)
        #expect(schedule.frame(from: 2, back: 0.2) == 1)
        #expect(schedule.frame(from: 2, back: 0.21) == 0)
        #expect(schedule.frame(from: 2, back: 0.3) == 0)
    }

    @Test("played backward past its start, a plan that loops goes on from its end and one that does not has ended")
    func backwardPastStart() {
        #expect(PlaybackSchedule(plan(delays: [0.1, 0.2, 0.1])).frame(from: 1, back: 0.11) == 2)
        #expect(PlaybackSchedule(plan(delays: [0.1, 0.2, 0.1])).frame(from: 1, back: 0.25) == 1)
        #expect(PlaybackSchedule(plan(delays: [0.1, 0.2, 0.1], loops: false)).frame(from: 1, back: 0.11) == nil)
    }
}
