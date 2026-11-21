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
        #expect(EditorAction(name: "trim-start", values: [2]) == .setTrimStart(Time(seconds: 2)))
        #expect(EditorAction(name: "trim-end", values: [7.5]) == .setTrimEnd(Time(seconds: 7.5)))
        #expect(EditorAction(name: "trim-start", values: []) == .setTrimStartAtPlayhead)
        #expect(EditorAction(name: "trim-end", values: []) == .setTrimEndAtPlayhead)
        #expect(EditorAction(name: "playhead", values: [3]) == .setPlayhead(Time(seconds: 3)))
        #expect(EditorAction(name: "step", values: [-2]) == .step(frames: -2))
        #expect(EditorAction(name: "step", values: []) == .step(frames: 1))
        #expect(EditorAction(name: "undo", values: []) == .undo)
        #expect(EditorAction(name: "redo", values: []) == .redo)
    }

    @Test("segment actions are named in text; moving an edge takes an index and then seconds")
    func segmentNames() {
        #expect(EditorAction(name: "split", values: [4]) == .split(Time(seconds: 4)))
        #expect(EditorAction(name: "split", values: []) == .splitAtPlayhead)
        #expect(EditorAction(name: "select", values: [1]) == .selectSegment(1))
        #expect(EditorAction(name: "select", values: []) == .selectSegment(nil))
        #expect(EditorAction(name: "delete", values: []) == .deleteSelection)
        #expect(EditorAction(name: "select-cut", values: [1]) == .selectCut(1))
        #expect(EditorAction(name: "join", values: [0]) == .joinSegment(0))
        #expect(EditorAction(name: "segment-start", values: [1, 4.5]) == .setSegmentStart(index: 1, Time(seconds: 4.5)))
        #expect(EditorAction(name: "segment-end", values: [0, 3]) == .setSegmentEnd(index: 0, Time(seconds: 3)))
    }

    @Test("a segment index that is not a whole number, or too many values, is not an action")
    func badSegmentValues() {
        #expect(EditorAction(name: "select", values: [1.5]) == nil)
        #expect(EditorAction(name: "segment-start", values: [1]) == nil)
        #expect(EditorAction(name: "trim-start", values: [1, 2]) == nil)
        #expect(EditorAction(name: "undo", values: [1]) == nil)
    }

    @Test("an unknown name, or a missing value, is not an action")
    func unknown() {
        #expect(EditorAction(name: "explode", values: []) == nil)
        #expect(EditorAction(name: "playhead", values: []) == nil)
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

    @Test("segment actions have the same effect as calling the editor")
    func performSegmentActions() {
        let editor = makeEditor()
        editor.perform(.split(Time(seconds: 4)))
        editor.perform(.setPlayhead(Time(seconds: 6)))
        editor.perform(.splitAtPlayhead)
        editor.perform(.setSegmentStart(index: 1, Time(seconds: 4.5)))
        editor.perform(.setSegmentEnd(index: 1, Time(seconds: 5.5)))
        editor.perform(.selectSegment(0))
        editor.perform(.deleteSelectedSegment)
        #expect(editor.segments == [
            TimeRange(start: Time(seconds: 4.5), end: Time(seconds: 5.5)),
            TimeRange(start: Time(seconds: 6), end: Time(seconds: 10))
        ])
    }
}
