// ABOUTME: Tests for the planner's time rules: segments, sampling, default frame rate, delays and looping.
// ABOUTME: Rule numbers refer to "Semantics" in docs/PROJECT_FORMAT.md.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

private func video(duration: Double = 10, rate: Double = 25) -> SourceInfo {
    SourceInfo(duration: Time(seconds: duration), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: rate)
}

private func centiseconds(_ plan: RenderPlan) -> [Int] {
    plan.frames.map { Int(($0.delay.seconds * 100).rounded()) }
}

@Suite("Planner: segments (rules 2 and 3)")
struct PlannerSegmentTests {
    @Test("a project with no segments keeps the whole source")
    func wholeSource() {
        #expect(normalizedSegments(of: Project(), in: video(duration: 10)) == [range(0, 10)])
    }

    @Test("segments are sorted by start")
    func sorted() {
        let project = Project(segments: [range(6, 8), range(1, 2)])
        #expect(normalizedSegments(of: project, in: video()) == [range(1, 2), range(6, 8)])
    }

    @Test("a segment ending past the source duration is clamped")
    func clamped() {
        let project = Project(segments: [range(8, 14)])
        #expect(normalizedSegments(of: project, in: video(duration: 10)) == [range(8, 10)])
    }

    @Test("a segment that is empty after clamping is dropped")
    func droppedWhenEmpty() {
        let project = Project(segments: [range(1, 2), range(12, 14)])
        #expect(normalizedSegments(of: project, in: video(duration: 10)) == [range(1, 2)])
    }

    @Test("touching segments stay distinct")
    func touchingStayDistinct() {
        let project = Project(segments: [range(0, 2), range(2, 4)])
        #expect(normalizedSegments(of: project, in: video()) == [range(0, 2), range(2, 4)])
    }

    @Test("edited time maps back to source time across a cut")
    func editedTimeAcrossCut() {
        let segments = [range(1, 3), range(6, 8)]
        #expect(sourceTime(atEditedTime: Time(seconds: 0), in: segments) == Time(seconds: 1))
        #expect(sourceTime(atEditedTime: Time(seconds: 1.5), in: segments) == Time(seconds: 2.5))
        #expect(sourceTime(atEditedTime: Time(seconds: 2), in: segments) == Time(seconds: 6))
        #expect(sourceTime(atEditedTime: Time(seconds: 3.5), in: segments) == Time(seconds: 7.5))
    }
}

@Suite("Planner: default frame rate (rule 8)")
struct PlannerDefaultFrameRateTests {
    @Test("the source rate is divided by the smallest whole number that gives 30 or less",
          arguments: [(60.0, 30.0), (30.0, 30.0), (25.0, 25.0), (24.0, 24.0), (120.0, 30.0), (50.0, 25.0), (59.94, 29.97)])
    func divisor(nominal: Double, expected: Double) {
        #expect(abs(defaultFrameRate(forNominalRate: nominal) - expected) < 0.0001)
    }

    @Test("an unknown source rate falls back to 25")
    func unknownRate() {
        #expect(defaultFrameRate(forNominalRate: 0) == 25)
    }
}

@Suite("Planner: sampling (rule 5)")
struct PlannerSamplingTests {
    @Test("the frame count is the edited duration times the frame rate, rounded up")
    func frameCount() throws {
        let plan = try plan(Project(segments: [range(2, 6)], fps: 25), source: video(), timing: .gif)
        #expect(plan.frames.count == 100)
    }

    @Test("a partial last frame still counts")
    func partialLastFrame() throws {
        let plan = try plan(Project(segments: [range(0, 0.41)], fps: 10), source: video(), timing: .gif)
        #expect(plan.frames.count == 5)
    }

    @Test("a segment shorter than one output frame gives one frame")
    func shorterThanOneFrame() throws {
        let plan = try plan(Project(segments: [range(3, 3.01)], fps: 10), source: video(), timing: .gif)
        #expect(plan.frames.map(\.sourceTime) == [Time(seconds: 3)])
    }

    @Test("frames sample source times at even steps from the segment start")
    func evenSteps() throws {
        let plan = try plan(Project(segments: [range(2, 3)], fps: 4), source: video(), timing: .gif)
        #expect(plan.frames.map(\.sourceTime.seconds) == [2, 2.25, 2.5, 2.75])
    }

    @Test("sampling skips a cut")
    func skipsCut() throws {
        let plan = try plan(Project(segments: [range(0, 1), range(5, 6)], fps: 2), source: video(), timing: .gif)
        #expect(plan.frames.map(\.sourceTime.seconds) == [0, 0.5, 5, 5.5])
    }

    @Test("with no frame rate given, the default rule applies")
    func defaultRate() throws {
        let plan = try plan(Project(segments: [range(0, 1)]), source: video(rate: 60), timing: .gif)
        #expect(plan.frames.count == 30)
    }

    @Test("the output size is the source size")
    func outputSize() throws {
        let plan = try plan(Project(), source: video(duration: 1), timing: .gif)
        #expect(plan.outputSize == PixelSize(width: 640, height: 360))
    }
}

@Suite("Planner: delays (rule 9)")
struct PlannerDelayTests {
    @Test("a rate GIF can show exactly gives equal delays")
    func exactRate() throws {
        let plan = try plan(Project(segments: [range(0, 1)], fps: 25), source: video(), timing: .gif)
        #expect(centiseconds(plan) == Array(repeating: 4, count: 25))
    }

    @Test("30 fps in GIF mixes delays of 3 and 4 with no accumulated error")
    func thirtyFramesPerSecond() throws {
        let plan = try plan(Project(segments: [range(0, 1)], fps: 30), source: video(), timing: .gif)
        let delays = centiseconds(plan)
        #expect(Set(delays) == [3, 4])
        #expect(delays.reduce(0, +) == 100)
    }

    @Test("24 fps in GIF mixes delays of 4 and 5 with no accumulated error")
    func twentyFourFramesPerSecond() throws {
        let plan = try plan(Project(segments: [range(0, 2)], fps: 24), source: video(), timing: .gif)
        let delays = centiseconds(plan)
        #expect(Set(delays) == [4, 5])
        #expect(delays.reduce(0, +) == 200)
    }

    @Test("a finer delay unit represents 60 fps closely")
    func millisecondUnit() throws {
        let timing = TimingModel(unitsPerSecond: 1000, minimumDelayUnits: 1, maximumFrameRate: nil)
        let plan = try plan(Project(segments: [range(0, 1)], fps: 60), source: video(), timing: timing)
        let milliseconds = plan.frames.map { Int(($0.delay.seconds * 1000).rounded()) }
        #expect(Set(milliseconds) == [16, 17])
        #expect(milliseconds.reduce(0, +) == 1000)
    }

    @Test("a delay under the format's minimum is raised to the minimum")
    func minimumDelay() throws {
        let timing = TimingModel(unitsPerSecond: 100, minimumDelayUnits: 2, maximumFrameRate: nil)
        let plan = try plan(Project(segments: [range(0, 0.1)], fps: 100), source: video(), timing: timing)
        #expect(centiseconds(plan) == Array(repeating: 2, count: 10))
    }
}

@Suite("Planner: looping and validation")
struct PlannerLoopAndValidationTests {
    @Test("forever loops and none does not (rule 11)")
    func loop() throws {
        #expect(try plan(Project(loop: .forever), source: video(duration: 1), timing: .gif).loopsForever)
        #expect(try !plan(Project(loop: .none), source: video(duration: 1), timing: .gif).loopsForever)
    }

    @Test("a frame rate above the format's maximum is an error")
    func rateAboveMaximum() {
        let problems = validate(Project(fps: 60), source: video(), timing: .gif)
        #expect(problems == [Problem(severity: .error, keyPath: "export.fps", message: "60 fps is above the maximum of 50 for this format")])
    }

    @Test("overlapping segments are an error")
    func overlap() {
        let problems = validate(Project(segments: [range(0, 3), range(2, 5)]), source: video(), timing: .gif)
        #expect(problems.map(\.keyPath) == ["timeline.segments[1]"])
        #expect(problems.map(\.severity) == [.error])
    }

    @Test("a segment whose end is not after its start is an error")
    func backwardsSegment() {
        let problems = validate(Project(segments: [range(4, 4)]), source: video(), timing: .gif)
        #expect(problems.map(\.keyPath) == ["timeline.segments[0]"])
        #expect(problems.map(\.severity) == [.error])
    }

    @Test("a segment outside the source is a warning")
    func outsideSource() {
        let problems = validate(Project(segments: [range(1, 2), range(12, 14)]), source: video(duration: 10), timing: .gif)
        #expect(problems.map(\.keyPath) == ["timeline.segments[1]"])
        #expect(problems.map(\.severity) == [.warning])
    }

    @Test("planning a project with errors throws them")
    func planThrows() {
        #expect(throws: ValidationFailure.self) {
            try plan(Project(fps: 60), source: video(), timing: .gif)
        }
    }

    @Test("a valid project has no problems")
    func valid() {
        #expect(validate(Project(segments: [range(1, 2)], fps: 25), source: video(), timing: .gif).isEmpty)
    }
}
