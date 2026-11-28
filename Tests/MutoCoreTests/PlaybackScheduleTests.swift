// ABOUTME: Tests for playback's timing: delays that are not rounded to a format's units, and which frame is on show at a moment.
// ABOUTME: The schedule is what the app asks at each refresh of the screen.

import MutoCore
import Testing

private func plan(delays: [Double], loops: Bool = true) -> RenderPlan {
    RenderPlan(
        outputSize: PixelSize(width: 8, height: 8), loopsForever: loops,
        frames: delays.enumerated().map { PlannedFrame(sourceTime: Time(seconds: Double($0.offset)), delay: Time(seconds: $0.element)) }
    )
}

@Suite("Playback timing")
struct PlaybackTimingTests {
    private let source = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 30000.0 / 1001)

    @Test("playback shows the frames the format's plan has, each for the same time, where GIF mixes delays of 3 and 4")
    func evenDelays() throws {
        let output = try MutoCore.plan(Project(), source: source, timing: .gif)
        let played = try MutoCore.plan(Project(), source: source, timing: TimingModel.gif.playback)
        #expect(played.frames.map(\.sourceTime) == output.frames.map(\.sourceTime))
        #expect(Set(output.frames.map { Int(($0.delay.seconds * 100).rounded()) }) == [3, 4])
        #expect(played.frames.allSatisfy { abs($0.delay.seconds - 1001.0 / 30000) < 0.000_002 })
        #expect(abs(played.duration.seconds - output.duration.seconds) < 0.01)
    }

    @Test("playback keeps the format's fastest frame rate and its shortest delay")
    func keepsLimits() {
        let playback = TimingModel.gif.playback
        #expect(playback.maximumFrameRate == 50)
        #expect(Double(playback.minimumDelayUnits) / Double(playback.unitsPerSecond) == 0.02)
    }
}

@Suite("Playback schedule")
struct PlaybackScheduleTests {
    @Test("a frame is on show from its start until the next one's")
    func frameAtTime() {
        let schedule = PlaybackSchedule(plan(delays: [0.1, 0.2, 0.1]))
        #expect(schedule.frame(from: 0, after: 0) == 0)
        #expect(schedule.frame(from: 0, after: 0.09) == 0)
        #expect(schedule.frame(from: 0, after: 0.1) == 1)
        #expect(schedule.frame(from: 0, after: 0.29) == 1)
        #expect(schedule.frame(from: 0, after: 0.3) == 2)
    }

    @Test("playback that began at a later frame is counted from that frame's start")
    func fromLaterFrame() {
        let schedule = PlaybackSchedule(plan(delays: [0.1, 0.2, 0.1]))
        #expect(schedule.frame(from: 1, after: 0) == 1)
        #expect(schedule.frame(from: 1, after: 0.19) == 1)
        #expect(schedule.frame(from: 1, after: 0.2) == 2)
    }

    @Test("a plan that loops starts again after its last frame, any number of times")
    func loops() {
        let schedule = PlaybackSchedule(plan(delays: [0.1, 0.2, 0.1]))
        #expect(schedule.frame(from: 0, after: 0.4) == 0)
        #expect(schedule.frame(from: 0, after: 0.55) == 1)
        #expect(schedule.frame(from: 2, after: 4 * 100 + 0.15) == 0)
    }

    @Test("a plan that does not loop has no frame after its last one has had its time")
    func ends() {
        let schedule = PlaybackSchedule(plan(delays: [0.1, 0.2, 0.1], loops: false))
        #expect(schedule.frame(from: 0, after: 0.39) == 2)
        #expect(schedule.frame(from: 0, after: 0.4) == nil)
    }

    @Test("a time a hair before a frame's start, as sums of delays give, shows that frame")
    func tolerance() {
        let schedule = PlaybackSchedule(plan(delays: Array(repeating: 1001.0 / 30000, count: 3000)))
        #expect(schedule.frame(from: 0, after: 2000 * 1001.0 / 30000) == 2000)
    }

    @Test("a frame comes on when the frames before it have had their time")
    func starts() {
        let schedule = PlaybackSchedule(plan(delays: [0.03, 0.04, 0.03]))
        #expect(schedule.start(of: 0) == Time(seconds: 0))
        #expect(abs(schedule.start(of: 2).seconds - 0.07) < 0.000_000_1)
    }

    @Test("a plan without frames has none to show")
    func empty() {
        #expect(PlaybackSchedule(plan(delays: [])).frame(from: 0, after: 0) == nil)
    }

    @Test("the frame after one is the next, or the first after the last of a plan that loops")
    func following() {
        #expect(PlaybackSchedule(plan(delays: [0.1, 0.1])).frame(after: 0) == 1)
        #expect(PlaybackSchedule(plan(delays: [0.1, 0.1])).frame(after: 1) == 0)
        #expect(PlaybackSchedule(plan(delays: [0.1, 0.1], loops: false)).frame(after: 1) == nil)
    }
}
