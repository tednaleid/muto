// ABOUTME: Tests for EditorAction: naming an edit as text and performing it on an editor.
// ABOUTME: Keyboard shortcuts and the dev server both reach the editor through these actions.

import MutoCore
import Testing

@Suite("Editor actions")
@MainActor
struct EditorActionTests {
    private func makeEditor() -> Editor {
        Editor(source: SourceInfo(
            duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25
        ))
    }

    @Test("actions are named in text, with a value where one is needed")
    func names() {
        #expect(EditorAction(name: "trim-start", value: 2) == .setTrimStart(Time(seconds: 2)))
        #expect(EditorAction(name: "trim-end", value: 7.5) == .setTrimEnd(Time(seconds: 7.5)))
        #expect(EditorAction(name: "trim-start", value: nil) == .setTrimStartAtPlayhead)
        #expect(EditorAction(name: "trim-end", value: nil) == .setTrimEndAtPlayhead)
        #expect(EditorAction(name: "playhead", value: 3) == .setPlayhead(Time(seconds: 3)))
        #expect(EditorAction(name: "step", value: -2) == .step(frames: -2))
        #expect(EditorAction(name: "step", value: nil) == .step(frames: 1))
        #expect(EditorAction(name: "undo", value: nil) == .undo)
        #expect(EditorAction(name: "redo", value: nil) == .redo)
    }

    @Test("an unknown name, or a missing value, is not an action")
    func unknown() {
        #expect(EditorAction(name: "explode", value: nil) == nil)
        #expect(EditorAction(name: "playhead", value: nil) == nil)
    }

    @Test("performing an action has the same effect as calling the editor")
    func perform() {
        let editor = makeEditor()
        editor.perform(.setTrimStart(Time(seconds: 2)))
        editor.perform(.setPlayhead(Time(seconds: 6)))
        editor.perform(.setTrimEndAtPlayhead)
        #expect(editor.segments == [TimeRange(start: Time(seconds: 2), end: Time(seconds: 6))])

        editor.perform(.undo)
        #expect(editor.segments == [TimeRange(start: Time(seconds: 2), end: Time(seconds: 10))])
        editor.perform(.redo)
        editor.perform(.step(frames: -25))
        #expect(abs(editor.playhead.seconds - 5) < 1e-9)
    }
}
