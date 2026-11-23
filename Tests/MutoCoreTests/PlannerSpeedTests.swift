// ABOUTME: Tests for the planner's speed rule: the output lasts the edited time divided by the speed.
// ABOUTME: Rule numbers refer to "Semantics" in docs/PROJECT_FORMAT.md.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

private let video = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25)

/// A GIF source whose frames are displayed for `delays` seconds each.
private func gif(_ delays: [Double]) -> SourceInfo {
    let total = delays.reduce(0, +)
    return SourceInfo(
        duration: Time(seconds: total), pixelSize: PixelSize(width: 64, height: 48),
        nominalFrameRate: Double(delays.count) / total, frameDurations: delays.map { Time(seconds: $0) }
    )
}

private func centiseconds(_ plan: RenderPlan) -> [Int] {
    plan.frames.map { Int(($0.delay.seconds * 100).rounded()) }
}

private func sourceTimes(_ plan: RenderPlan) -> [Double] {
    plan.frames.map { ($0.sourceTime.seconds * 1000).rounded() / 1000 }
}

@Suite("Planner: speed (rules 4, 5 and 7)")
struct PlannerSpeedTests {
    @Test("the output lasts the edited time divided by the speed, and its frames keep their delays")
    func duration() throws {
        let plan = try plan(Project(speed: 2, fps: 10), source: video, timing: .gif)
        #expect(plan.frames.count == 50)
        #expect(centiseconds(plan).allSatisfy { $0 == 10 })
        #expect(sourceTimes(plan).prefix(4) == [0, 0.2, 0.4, 0.6])
    }

    @Test("a high speed at a low frame rate skips source frames, and a partial last frame still counts")
    func fast() throws {
        let plan = try plan(Project(speed: 4, fps: 5), source: video, timing: .gif)
        #expect(plan.frames.count == 13)
        #expect(sourceTimes(plan).prefix(3) == [0, 0.8, 1.6])
        #expect(sourceTimes(plan).last == 9.6)
    }

    @Test("a low speed samples the same source frame several times")
    func slow() throws {
        let plan = try plan(Project(segments: [range(2, 3)], speed: 0.25, fps: 10), source: video, timing: .gif)
        #expect(plan.frames.count == 40)
        // The source shows a frame for 0.04 s, and the samples are 0.025 s apart.
        #expect(sourceTimes(plan).prefix(4) == [2, 2.025, 2.05, 2.075])
    }

    @Test("sampling at a speed skips a cut")
    func acrossACut() throws {
        let plan = try plan(Project(segments: [range(0, 1), range(5, 6)], speed: 2, fps: 4), source: video, timing: .gif)
        #expect(sourceTimes(plan) == [0, 0.5, 5, 5.5])
    }

    @Test("a GIF's own frames are each shown for their time divided by the speed, with a cut inside a frame")
    func sourceFrames() throws {
        let project = Project(segments: [range(0, 0.24), range(0.4, 0.7)], speed: 2)
        let plan = try plan(project, source: gif([0.2, 0.1, 0.4]), timing: .gif)
        #expect(centiseconds(plan) == [10, 2, 15])
        #expect(sourceTimes(plan) == [0, 0.2, 0.4])
    }

    @Test("a speed under 0.25 or over 4 is an error", arguments: [0.2, 4.5, 0, -1])
    func outOfRange(speed: Double) {
        let problems = validate(Project(speed: speed), source: video, timing: .gif)
        #expect(problems == [Problem(severity: .error, keyPath: "timeline.speed", message: "must be from 0.25 to 4")])
    }

    @Test("the ends of the range are speeds", arguments: [0.25, 1, 4])
    func inRange(speed: Double) {
        #expect(validate(Project(speed: speed), source: video, timing: .gif).isEmpty)
    }
}
