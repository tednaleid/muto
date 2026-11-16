// ABOUTME: Tests for planning with the frame rate "source": a GIF source's own frames and delays are kept.
// ABOUTME: Rule numbers refer to "Semantics" in docs/PROJECT_FORMAT.md.

import Foundation
import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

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

@Suite("Planner: source frames (rules 7, 8 and 9)")
struct PlannerSourceFramesTests {
    private let uneven = gif([0.1, 0.05, 0.2])

    @Test("an empty project on a GIF source keeps every frame and its delay")
    func wholeSource() throws {
        let plan = try plan(Project(), source: uneven, timing: .gif)
        #expect(centiseconds(plan) == [10, 5, 20])
        #expect(sourceTimes(plan) == [0, 0.1, 0.15])
    }

    @Test("a frame partly inside a segment is shown for the part that is inside")
    func clipped() throws {
        let plan = try plan(Project(segments: [range(0.05, 0.2)]), source: uneven, timing: .gif)
        #expect(centiseconds(plan) == [5, 5, 5])
        #expect(sourceTimes(plan) == [0.05, 0.1, 0.15])
    }

    @Test("a cut in the middle of a frame's display ends that frame early")
    func cutInsideAFrame() throws {
        let plan = try plan(Project(segments: [range(0, 0.12), range(0.2, 0.35)]), source: uneven, timing: .gif)
        #expect(centiseconds(plan) == [10, 2, 15])
        #expect(sourceTimes(plan) == [0, 0.1, 0.2])
    }

    @Test("touching segments plan the same as their union")
    func touching() throws {
        let split = try plan(Project(segments: [range(0, 0.12), range(0.12, 0.35)]), source: uneven, timing: .gif)
        #expect(try split == plan(Project(), source: uneven, timing: .gif))
    }

    @Test("delays are rounded on their running total, so the error never accumulates")
    func cumulativeRounding() throws {
        let plan = try plan(Project(), source: gif([0.033, 0.033, 0.033, 0.033]), timing: .gif)
        #expect(centiseconds(plan) == [3, 4, 3, 3])
    }

    @Test("a frame that only touches a segment through rounding error gives no output frame")
    func roundingSliver() throws {
        let source = gif([Double](repeating: 0.04, count: 82))
        let plan = try plan(Project(segments: [range(0, 1), range(2, 3.28)]), source: source, timing: .gif)
        #expect(plan.frames.count == 57)
        #expect(centiseconds(plan).reduce(0, +) == 228)
    }

    @Test("a delay under the format's minimum is raised to it")
    func minimumDelay() throws {
        let plan = try plan(Project(), source: gif([0.01, 0.1]), timing: .gif)
        #expect(centiseconds(plan) == [2, 10])
    }

    @Test("a GIF source can still be sampled at a fixed frame rate")
    func fixedRate() throws {
        let plan = try plan(Project(fps: 10), source: uneven, timing: .gif)
        #expect(centiseconds(plan) == [10, 10, 10, 10])
        #expect(sourceTimes(plan) == [0, 0.1, 0.2, 0.3])
    }

    @Test("the frame rate \"source\" on a source without frame delays is an error")
    func needsFrameDelays() {
        let video = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 64, height: 48), nominalFrameRate: 25)
        let problems = validate(Project(fps: .source), source: video, timing: .gif)
        #expect(problems == [Problem(severity: .error, keyPath: "export.fps", message: "\"source\" needs a GIF source")])
    }

    @Test("a frame rate is written as a number or as \"source\"")
    func coding() throws {
        let encoded = try JSONEncoder().encode([FrameRate.fixed(12.5), .source])
        #expect(String(bytes: encoded, encoding: .utf8) == "[12.5,\"source\"]")
        #expect(try JSONDecoder().decode([FrameRate].self, from: encoded) == [.fixed(12.5), .source])
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([FrameRate].self, from: Data("[\"fast\"]".utf8)) }
    }
}
