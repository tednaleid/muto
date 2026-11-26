// ABOUTME: Tests for Editor: trimming, undo and redo, gestures, and the playhead.
// ABOUTME: The editor is driven here exactly as the views and the dev server drive it.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

@MainActor
private func makeEditor(duration: Double = 10, rate: Double = 25) -> Editor {
    Editor(source: SourceInfo(
        duration: Time(seconds: duration), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: rate
    ))
}

@Suite("Editor: trimming")
@MainActor
struct EditorTrimTests {
    @Test("a new editor keeps the whole source and has nothing to undo")
    func initialState() {
        let editor = makeEditor()
        #expect(editor.segments == [range(0, 10)])
        #expect(editor.playhead == .zero)
        #expect(!editor.canUndo)
        #expect(!editor.canRedo)
    }

    @Test("setting the trim start moves the start of the first segment")
    func trimStart() {
        let editor = makeEditor()
        editor.setTrimStart(Time(seconds: 2))
        #expect(editor.segments == [range(2, 10)])
    }

    @Test("setting the trim end moves the end of the last segment")
    func trimEnd() {
        let editor = makeEditor()
        editor.setTrimEnd(Time(seconds: 4))
        #expect(editor.segments == [range(0, 4)])
    }

    @Test("the trim start cannot pass the end; one source frame always remains")
    func trimStartClampsToEnd() {
        let editor = makeEditor(rate: 25)
        editor.setTrimEnd(Time(seconds: 4))
        editor.setTrimStart(Time(seconds: 9))
        #expect(editor.segments == [range(3.96, 4)])
    }

    @Test("the trim end cannot pass the start; one source frame always remains")
    func trimEndClampsToStart() {
        let editor = makeEditor(rate: 25)
        editor.setTrimStart(Time(seconds: 2))
        editor.setTrimEnd(Time(seconds: 1))
        #expect(editor.segments == [range(2, 2.04)])
    }

    @Test("trim positions are clamped to the source")
    func clampsToSource() {
        let editor = makeEditor(duration: 10)
        editor.setTrimStart(Time(seconds: -3))
        editor.setTrimEnd(Time(seconds: 99))
        #expect(editor.segments == [range(0, 10)])
    }
}

@Suite("Editor: undo and redo")
@MainActor
struct EditorUndoTests {
    @Test("undo restores the project before the edit, and redo applies it again")
    func undoRedo() {
        let editor = makeEditor()
        let original = editor.project
        editor.setTrimStart(Time(seconds: 2))
        let edited = editor.project
        #expect(editor.canUndo)

        editor.undo()
        #expect(editor.project == original)
        #expect(editor.canRedo)

        editor.redo()
        #expect(editor.project == edited)
        #expect(!editor.canRedo)
    }

    @Test("a new edit clears redo")
    func editClearsRedo() {
        let editor = makeEditor()
        editor.setTrimStart(Time(seconds: 2))
        editor.undo()
        editor.setTrimEnd(Time(seconds: 5))
        #expect(!editor.canRedo)
    }

    @Test("an edit that changes nothing adds no undo step")
    func noChangeNoStep() {
        let editor = makeEditor()
        editor.setTrimStart(Time(seconds: 2))
        editor.undo()
        editor.setTrimStart(Time(seconds: 0))
        #expect(!editor.canUndo)
    }

    @Test("the edits inside one gesture undo as one step")
    func gestureIsOneStep() {
        let editor = makeEditor()
        let original = editor.project
        editor.beginGesture()
        editor.setTrimStart(Time(seconds: 1))
        editor.setTrimStart(Time(seconds: 2))
        editor.setTrimStart(Time(seconds: 3))
        editor.endGesture()
        #expect(editor.segments == [range(3, 10)])

        editor.undo()
        #expect(editor.project == original)
        #expect(!editor.canUndo)
    }

    @Test("undo during a gesture undoes what the gesture has done so far, and the gesture carries on from there")
    func undoDuringGesture() {
        let editor = makeEditor()
        editor.setTrimStart(Time(seconds: 1))
        editor.beginGesture()
        editor.setTrimStart(Time(seconds: 2))
        editor.undo()
        #expect(editor.segments == [range(1, 10)])
        editor.redo()
        #expect(editor.segments == [range(2, 10)])
        editor.setTrimStart(Time(seconds: 3))
        editor.setTrimStart(Time(seconds: 4))
        editor.endGesture()
        editor.undo()
        #expect(editor.segments == [range(2, 10)])
        editor.undo()
        #expect(editor.segments == [range(1, 10)])
    }

    @Test("a gesture that changes nothing adds no undo step")
    func emptyGesture() {
        let editor = makeEditor()
        editor.beginGesture()
        editor.endGesture()
        #expect(!editor.canUndo)
    }

    @Test("a gesture begun while another is open ends that one, so each is its own undo step")
    func gestureInsideGesture() {
        let editor = makeEditor()
        editor.beginGesture()
        editor.setTrimStart(Time(seconds: 1))
        editor.beginGesture()
        editor.setTrimStart(Time(seconds: 2))
        editor.endGesture()
        editor.undo()
        #expect(editor.segments == [range(1, 10)])
        editor.undo()
        #expect(editor.segments == [range(0, 10)])
    }

    @Test("undo and redo with nothing to do change nothing")
    func nothingToDo() {
        let editor = makeEditor()
        let original = editor.project
        editor.undo()
        editor.redo()
        #expect(editor.project == original)
    }

    @Test("undo leaves the playhead where it is")
    func undoKeepsPlayhead() {
        let editor = makeEditor()
        editor.setTrimStart(Time(seconds: 2))
        editor.setPlayhead(Time(seconds: 5))
        editor.undo()
        #expect(editor.playhead == Time(seconds: 5))
    }
}

@Suite("Editor: playhead and change notification")
@MainActor
struct EditorPlayheadTests {
    @Test("the playhead is clamped to the source")
    func clamped() {
        let editor = makeEditor(duration: 10)
        editor.setPlayhead(Time(seconds: 12))
        #expect(editor.playhead == Time(seconds: 10))
        editor.setPlayhead(Time(seconds: -1))
        #expect(editor.playhead == .zero)
    }

    @Test("stepping moves the playhead by whole source frames")
    func stepping() {
        let editor = makeEditor(rate: 25)
        editor.step(frames: 3)
        #expect(abs(editor.playhead.seconds - 0.12) < 1e-9)
        editor.step(frames: -1)
        #expect(abs(editor.playhead.seconds - 0.08) < 1e-9)
        editor.step(frames: -10)
        #expect(editor.playhead == .zero)
    }

    @Test("the trim start and end can be set at the playhead")
    func trimAtPlayhead() {
        let editor = makeEditor()
        editor.setPlayhead(Time(seconds: 3))
        editor.setTrimStartAtPlayhead()
        editor.setPlayhead(Time(seconds: 7))
        editor.setTrimEndAtPlayhead()
        #expect(editor.segments == [range(3, 7)])
    }

    @Test("every change to the project or the playhead notifies the listener")
    func notifies() {
        let editor = makeEditor()
        var count = 0
        editor.onChange = { count += 1 }
        editor.setTrimStart(Time(seconds: 2))
        editor.setPlayhead(Time(seconds: 3))
        editor.undo()
        editor.redo()
        #expect(count == 4)
    }

    @Test("the editor plans its own project")
    func plans() throws {
        let editor = makeEditor(rate: 25)
        editor.setTrimStart(Time(seconds: 2))
        editor.setTrimEnd(Time(seconds: 4))
        #expect(try editor.plan(timing: .gif).frames.count == 50)
    }
}
