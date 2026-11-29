// ABOUTME: Tests for the edges of what a project can hold: numbers that are not finite, sizes no GIF can have, and a project that keeps nothing.
// ABOUTME: Each is a validation error with its key path, where planning would otherwise trap or give frames the project never kept.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

private let video = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25)

private func errors(_ project: Project) -> [String] {
    validate(project, source: video, timing: .gif).filter { $0.severity == .error }.map(\.keyPath)
}

@Suite("Planner: the edges of a project")
struct PlannerEdgeTests {
    @Test("a number that is not finite is an error where it is, and nothing is planned", arguments: [Double.nan, .infinity, -.infinity])
    func notFinite(value: Double) {
        #expect(errors(Project(fps: .fixed(value))) == ["export.fps"])
        #expect(errors(Project(scale: value)) == ["export.scale"])
        #expect(errors(Project(speed: value)) == ["timeline.speed"])
        #expect(errors(Project(segments: [range(value, 5)])) == ["timeline.segments[0]"])
        #expect(errors(Project(zoom: [ZoomRegion(range: range(1, 2), scale: value)])) == ["zoom[0]"])
        #expect(errors(Project(zoom: [ZoomRegion(range: range(1, 2), scale: 1, centerX: value)])) == ["zoom[0]"])
        #expect(errors(Project(zoom: [ZoomRegion(range: range(1, 2), scale: 1, ease: value)])) == ["zoom[0]"])
        #expect(errors(Project(captions: [Caption(text: "a", range: range(1, value))])) == ["captions[0]"])
        #expect(errors(Project(captions: [Caption(text: "a", range: range(1, 2), x: value)])) == ["captions[0]"])
        #expect(errors(Project(captionStyle: CaptionStyle(size: value))) == ["caption_style"])
        #expect(throws: ValidationFailure.self) { try plan(Project(fps: .fixed(value)), source: video, timing: .gif) }
    }

    @Test("an output larger than a GIF can be is an error")
    func tooLarge() {
        #expect(errors(Project(scale: 1e17)) == ["export.scale"])
        #expect(errors(Project(scale: 200)) == ["export.scale"])
        #expect(errors(Project(width: 70000)) == ["export.width"])
        #expect(errors(Project(height: 70000)) == ["export.height"])
        #expect(errors(Project(scale: 100)).isEmpty)
    }

    @Test("a project that keeps no part of the source is an error")
    func keepsNothing() {
        #expect(errors(Project(segments: [])) == ["timeline.segments"])
        #expect(errors(Project(segments: [range(12, 14)])) == ["timeline.segments"])
        #expect(errors(Project(segments: [range(12, 14), range(1, 2)])).isEmpty)
    }

    @Test("an edited time at the join of two segments is in the second, whatever the first's length comes to in floating point")
    func join() {
        let segments = [range(4.1, 4.2), range(6, 7)]
        #expect(sourceTime(atEditedTime: Time(seconds: 0.1), in: segments) == Time(seconds: 6))
        #expect(abs(sourceTime(atEditedTime: Time(seconds: 0.05), in: segments).seconds - 4.15) < 1e-9)
    }

    @Test("a source time is found among a palindrome's forward frames, so playback from it goes forward")
    func palindromeLookup() {
        let frames = [0, 1, 2, 3, 2, 1].map { PlannedFrame(sourceTime: Time(seconds: $0), delay: Time(seconds: 0.1)) }
        let plan = RenderPlan(outputSize: PixelSize(width: 4, height: 4), loopsForever: true, frames: frames)
        #expect(plan.frameIndex(forSourceTime: Time(seconds: 2)) == 2)
        #expect(plan.frameIndex(forSourceTime: Time(seconds: 1.5)) == 1)
        #expect(plan.frameIndex(forSourceTime: Time(seconds: 9)) == 3)
    }
}

@Suite("Editor: values it does not take")
@MainActor
struct EditorRefusalTests {
    @Test("an action is not made from a value that is not finite, or from a step that is not a whole number of frames")
    func actions() {
        #expect(EditorAction(name: "speed", values: [.nan]) == nil)
        #expect(EditorAction(name: "zoom-scale", values: [0, .infinity]) == nil)
        #expect(EditorAction(name: "step", values: [1.5]) == nil)
        #expect(EditorAction(name: "step", values: [.nan]) == nil)
        #expect(EditorAction(name: "step", values: [-3]) == .step(frames: -3))
    }

    @Test("a frame rate the source cannot have is not set")
    func frameRate() {
        let editor = Editor(source: video)
        editor.setFrameRate(.fixed(0))
        editor.setFrameRate(.fixed(.nan))
        editor.setFrameRate(.source)
        #expect(editor.project.fps == nil)
        #expect(!editor.canUndo)
        editor.setFrameRate(.fixed(12))
        #expect(editor.project.fps == .fixed(12))
    }
}
