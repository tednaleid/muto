// ABOUTME: Tests for the planner's loop rules: playing once, looping, and the palindrome's reversed frames.
// ABOUTME: Rule numbers refer to "Semantics" in docs/PROJECT_FORMAT.md.

import MutoCore
import Testing

/// A source of 25 frames a second, so a segment of `frames` twenty-fifths plans that many frames at 25 fps.
private func plan(frames: Int, loop: LoopMode) throws -> RenderPlan {
    let source = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25)
    let segment = TimeRange(start: Time(seconds: 1), end: Time(seconds: 1 + Double(frames) / 25))
    return try MutoCore.plan(Project(segments: [segment], fps: 25, loop: loop), source: source, timing: .gif)
}

@Suite("Planner: loop (rules 10 and 11)")
struct PlannerLoopTests {
    @Test("forever loops without end, and none plays one time")
    func loopsForever() throws {
        #expect(try plan(frames: 4, loop: .forever).loopsForever)
        #expect(try !plan(frames: 4, loop: .none).loopsForever)
    }

    @Test("a palindrome appends the frames in reverse, leaving out both ends, and loops without end")
    func palindrome() throws {
        let forward = try plan(frames: 5, loop: .forever).frames
        let palindrome = try plan(frames: 5, loop: .palindrome)
        #expect(forward.count == 5)
        #expect(palindrome.frames == forward + [forward[3], forward[2], forward[1]])
        #expect(palindrome.loopsForever)
    }

    @Test("a palindrome of one or two frames is unchanged")
    func shortPalindrome() throws {
        #expect(try plan(frames: 1, loop: .palindrome).frames == plan(frames: 1, loop: .forever).frames)
        #expect(try plan(frames: 2, loop: .palindrome).frames == plan(frames: 2, loop: .forever).frames)
    }

    @Test("a quality outside 1 to 100 is an error")
    func quality() {
        let source = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25)
        for quality in [0, 101, -5] {
            let problems = validate(Project(quality: quality), source: source, timing: .gif)
            #expect(problems.map(\.keyPath) == ["export.quality"])
        }
        #expect(validate(Project(quality: 1), source: source, timing: .gif).isEmpty)
        #expect(validate(Project(quality: 100), source: source, timing: .gif).isEmpty)
    }
}
