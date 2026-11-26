// ABOUTME: Tests for captions: their validation, how the planner gives each its style, and when a renderer draws them.
// ABOUTME: Drawing itself belongs to an adapter; here a recording renderer says what it was asked to draw.

import Foundation
import MutoCore
import Testing

private let video = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25)

private func caption(_ text: String, _ start: Double, _ end: Double) -> Caption {
    Caption(text: text, range: TimeRange(start: Time(seconds: start), end: Time(seconds: end)))
}

private func errors(_ project: Project) -> [Problem] {
    validate(project, source: video, timing: .gif).filter { $0.severity == .error }
}

@Suite("Captions")
struct CaptionTests {
    @Test("a colour is six hexadecimal digits after a hash")
    func colour() {
        #expect(CaptionColor(hex: "#FF8000") == CaptionColor(red: 255, green: 128, blue: 0))
        #expect(CaptionColor(hex: "#ff8000") == CaptionColor(red: 255, green: 128, blue: 0))
        #expect(CaptionColor(hex: "FF8000") == nil)
        #expect(CaptionColor(hex: "#FF80") == nil)
        #expect(CaptionColor(hex: "#GG8000") == nil)
    }

    @Test("a project has no captions, and a style in the lower middle of the frame, unless it says otherwise")
    func defaults() {
        let project = Project()
        #expect(project.captions.isEmpty)
        #expect(project.captionStyle == CaptionStyle(x: 0.5, y: 0.9, size: 0.08, color: "#FFFFFF"))
        #expect(errors(project).isEmpty)
    }

    @Test("a caption without text is a warning, and one whose end is not after its start is an error")
    func textAndRange() {
        #expect(validate(Project(captions: [caption("  \n", 1, 2)]), source: video, timing: .gif) == [
            Problem(severity: .warning, keyPath: "captions[0].text", message: "is empty, so nothing is drawn")
        ])
        #expect(errors(Project(captions: [caption("ok", 1, 2), caption("late", 3, 3)])) == [
            Problem(severity: .error, keyPath: "captions[1]", message: "the end must be after the start")
        ])
    }

    @Test("a caption wholly outside the source is a warning")
    func outsideSource() {
        let problems = validate(Project(captions: [caption("late", 10, 12)]), source: video, timing: .gif)
        #expect(problems == [Problem(severity: .warning, keyPath: "captions[0]", message: "lies outside the source and is never shown")])
    }

    @Test("a position is a fraction of the frame, a size is from 0.02 to 0.5 of its height, and a colour is written #RRGGBB")
    func styleRanges() {
        var one = caption("hi", 1, 2)
        one.x = 1.2
        one.y = -0.1
        one.size = 0.6
        one.color = "red"
        #expect(errors(Project(captions: [one])) == [
            Problem(severity: .error, keyPath: "captions[0].x", message: "must be from 0 to 1"),
            Problem(severity: .error, keyPath: "captions[0].y", message: "must be from 0 to 1"),
            Problem(severity: .error, keyPath: "captions[0].size", message: "must be from 0.02 to 0.5"),
            Problem(severity: .error, keyPath: "captions[0].color", message: "must be a colour written as #RRGGBB")
        ])
        #expect(errors(Project(captionStyle: CaptionStyle(x: 0.5, y: 0.9, size: 0.01, color: "#FFFFFF"))) == [
            Problem(severity: .error, keyPath: "caption_style.size", message: "must be from 0.02 to 0.5")
        ])
    }

    @Test("the plan gives each caption the project's style, except where the caption sets its own")
    func plannedStyle() throws {
        var own = caption("own", 4, 6)
        own.y = 0.1
        own.color = "#FFFF00"
        let project = Project(captions: [caption("plain", 1, 2), own], captionStyle: CaptionStyle(x: 0.4, y: 0.8, size: 0.1, color: "#00FF00"))
        let planned = try plan(project, source: video, timing: .gif).captions
        #expect(planned == [
            PlannedCaption(
                text: "plain", range: TimeRange(start: Time(seconds: 1), end: Time(seconds: 2)),
                x: 0.4, y: 0.8, size: 0.1, color: CaptionColor(red: 0, green: 255, blue: 0)
            ),
            PlannedCaption(
                text: "own", range: TimeRange(start: Time(seconds: 4), end: Time(seconds: 6)),
                x: 0.4, y: 0.1, size: 0.1, color: CaptionColor(red: 255, green: 255, blue: 0)
            )
        ])
    }

    @Test("a caption is shown from its start up to, and not at, its end")
    func shownAt() throws {
        let planned = try plan(Project(captions: [caption("a", 1, 2), caption("b", 1.5, 3)]), source: video, timing: .gif)
        #expect(planned.captions(at: Time(seconds: 0.99)).map(\.text) == [])
        #expect(planned.captions(at: Time(seconds: 1)).map(\.text) == ["a"])
        #expect(planned.captions(at: Time(seconds: 1.5)).map(\.text) == ["a", "b"])
        #expect(planned.captions(at: Time(seconds: 2)).map(\.text) == ["b"])
        #expect(planned.captions(at: Time(seconds: 3)).map(\.text) == [])
    }

    @Test("a frame is drawn on only when a caption is shown at its source time, and the drawn frame is the one returned")
    func drawnWhenShown() async throws {
        let planned = try plan(Project(captions: [caption("a", 1, 2)]), source: video, timing: .gif)
        let renderer = RecordingRenderer(info: video)
        let composed = renderer.composed(for: planned)
        let size = PixelSize(width: 64, height: 36)

        let before = try await composed.frame(at: Time(seconds: 0.5), size: size)
        #expect(renderer.drawn.isEmpty)
        #expect(before.bytes[0] == 1)

        let during = try await composed.frame(at: Time(seconds: 1.5), size: size)
        #expect(renderer.drawn.map(\.texts) == [["a"]])
        #expect(renderer.drawn.map(\.size) == [size])
        #expect(during.bytes[0] == RecordingRenderer.drawnValue)
    }

    @Test("frames read in order are drawn on in the same way")
    func drawnInOrder() async throws {
        let planned = try plan(Project(captions: [caption("a", 1, 2)]), source: video, timing: .gif)
        let renderer = RecordingRenderer(info: video)
        let reader = renderer.composed(for: planned).makeSequentialReader()
        let size = PixelSize(width: 64, height: 36)
        #expect(try await reader.frame(at: Time(seconds: 0.5), size: size).bytes[0] == 1)
        #expect(try await reader.frame(at: Time(seconds: 1.5), size: size).bytes[0] == RecordingRenderer.drawnValue)
        #expect(renderer.readerRequests.first?.count == 2)
    }

    @Test("captions are drawn after the crop, on a frame of the size asked for (rule 12)")
    func drawnAfterCrop() async throws {
        let project = Project(crop: PixelRect(x: 320, y: 0, width: 320, height: 360), captions: [caption("a", 0, 5)])
        let planned = try plan(project, source: video, timing: .gif)
        let renderer = RecordingRenderer(info: video)
        _ = try await renderer.composed(for: planned).frame(at: Time(seconds: 1), size: planned.outputSize)
        #expect(renderer.requests.map(\.size) == [PixelSize(width: 640, height: 360)])
        #expect(renderer.drawn.map(\.size) == [PixelSize(width: 320, height: 360)])
    }

    @Test("a plan without captions is read through the crop alone")
    func noCaptions() async throws {
        let planned = try plan(Project(), source: video, timing: .gif)
        let renderer = RecordingRenderer(info: video)
        _ = try await renderer.composed(for: planned).frame(at: Time(seconds: 1), size: planned.outputSize)
        #expect(renderer.drawn.isEmpty)
    }

    @Test("export and the size estimate draw the plan's captions")
    func exported() async throws {
        let project = Project(segments: [TimeRange(start: .zero, end: Time(seconds: 1))], captions: [caption("a", 0.5, 5)], fps: .fixed(10))
        let planned = try plan(project, source: video, timing: .gif)
        let renderer = RecordingRenderer(info: video)
        let encoder = RecordingEncoder()
        try await export(planned, quality: 90, renderer: renderer, encoder: encoder, to: URL(fileURLWithPath: "/tmp/unused.gif"))
        #expect(encoder.appended.map(\.firstByte) == [1, 2, 3, 4, 5] + Array(repeating: RecordingRenderer.drawnValue, count: 5))
    }

    @Test("the outline is black or white, whichever stands out more from the letters")
    func outline() {
        let black = CaptionColor(red: 0, green: 0, blue: 0)
        #expect(CaptionColor.white.outline == black)
        #expect(black.outline == .white)
        #expect(CaptionColor(hex: "#FFE000")?.outline == black)
        #expect(CaptionColor(hex: "#FF0000")?.outline == black)
        #expect(CaptionColor(hex: "#0000C0")?.outline == .white)
        #expect(CaptionColor(hex: "#802020")?.outline == .white)
    }
}
