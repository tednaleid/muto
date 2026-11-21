// ABOUTME: Tests for Editor: splitting, selecting and deleting segments, and trimming any segment's edges.
// ABOUTME: Also covers how the trim start and end, and stepping, behave once there are cuts.

import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

/// A 10 second source at 25 fps, split at each of `times`.
@MainActor
private func makeEditor(splitAt times: [Double] = []) -> Editor {
    let editor = Editor(source: SourceInfo(
        duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25
    ))
    for time in times { editor.split(at: Time(seconds: time)) }
    return editor
}

@Suite("Editor: splitting")
@MainActor
struct EditorSplitTests {
    @Test("a split divides the segment under it into two touching segments")
    func split() {
        let editor = makeEditor()
        editor.split(at: Time(seconds: 4))
        #expect(editor.segments == [range(0, 4), range(4, 10)])
    }

    @Test("a split removes nothing, so the plan is unchanged")
    func planUnchanged() throws {
        let editor = makeEditor()
        let before = try editor.plan(timing: .gif)
        editor.split(at: Time(seconds: 4))
        #expect(try editor.plan(timing: .gif) == before)
    }

    @Test("a split acts on the segment that contains the time")
    func splitsTheRightSegment() {
        let editor = makeEditor(splitAt: [4])
        editor.split(at: Time(seconds: 7))
        #expect(editor.segments == [range(0, 4), range(4, 7), range(7, 10)])
    }

    @Test("a split closer than one source frame to an edge does nothing")
    func tooCloseToAnEdge() {
        let editor = makeEditor(splitAt: [4])
        editor.split(at: Time(seconds: 4.01))
        editor.split(at: Time(seconds: 3.99))
        editor.split(at: Time(seconds: 0))
        editor.split(at: Time(seconds: 10))
        #expect(editor.segments == [range(0, 4), range(4, 10)])
    }

    @Test("a split inside a cut does nothing")
    func insideACut() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.selectSegment(1)
        editor.deleteSelectedSegment()
        editor.split(at: Time(seconds: 5))
        #expect(editor.segments == [range(0, 4), range(6, 10)])
    }

    @Test("a split is one undo step, and can be made at the playhead")
    func undoAndPlayhead() {
        let editor = makeEditor()
        editor.setPlayhead(Time(seconds: 3))
        editor.splitAtPlayhead()
        #expect(editor.segments == [range(0, 3), range(3, 10)])
        editor.undo()
        #expect(editor.segments == [range(0, 10)])
        #expect(!editor.canUndo)
    }
}

@Suite("Editor: selecting and deleting segments")
@MainActor
struct EditorSelectionTests {
    @Test("nothing is selected at first; a segment is selected by its position in order")
    func select() {
        let editor = makeEditor(splitAt: [4])
        #expect(editor.selectedSegment == nil)
        editor.selectSegment(1)
        #expect(editor.selectedSegment == 1)
        editor.selectSegment(nil)
        #expect(editor.selectedSegment == nil)
    }

    @Test("selecting a segment that does not exist selects nothing")
    func selectOutOfRange() {
        let editor = makeEditor(splitAt: [4])
        editor.selectSegment(1)
        editor.selectSegment(2)
        #expect(editor.selectedSegment == nil)
    }

    @Test("selecting notifies the listener but is not an undo step")
    func selectionIsSessionState() {
        let editor = makeEditor(splitAt: [4])
        editor.undo()
        var count = 0
        editor.onChange = { count += 1 }
        editor.selectSegment(0)
        #expect(count == 1)
        #expect(!editor.canUndo)
    }

    @Test("deleting the selected segment leaves a cut and selects nothing")
    func delete() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.selectSegment(1)
        editor.deleteSelectedSegment()
        #expect(editor.segments == [range(0, 4), range(6, 10)])
        #expect(editor.selectedSegment == nil)
        editor.undo()
        #expect(editor.segments == [range(0, 4), range(4, 6), range(6, 10)])
    }

    @Test("deleting with nothing selected does nothing")
    func deleteNothing() {
        let editor = makeEditor(splitAt: [4])
        editor.deleteSelectedSegment()
        #expect(editor.segments == [range(0, 4), range(4, 10)])
    }

    @Test("the only segment cannot be deleted")
    func deleteOnly() {
        let editor = makeEditor()
        editor.selectSegment(0)
        editor.deleteSelectedSegment()
        #expect(editor.segments == [range(0, 10)])
        #expect(!editor.canUndo)
    }

    @Test("a playhead inside a deleted segment moves to the start of the next segment, or the end of the last")
    func deleteMovesPlayhead() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.setPlayhead(Time(seconds: 5))
        editor.selectSegment(1)
        editor.deleteSelectedSegment()
        #expect(editor.playhead == Time(seconds: 6))

        editor.setPlayhead(Time(seconds: 8))
        editor.selectSegment(1)
        editor.deleteSelectedSegment()
        #expect(editor.playhead == Time(seconds: 4))
    }

    @Test("a split keeps the selection on the same segment, unless that segment was the one split")
    func splitAndSelection() {
        let editor = makeEditor(splitAt: [4])
        editor.selectSegment(1)
        editor.split(at: Time(seconds: 2))
        #expect(editor.selectedSegment == 2)
        editor.split(at: Time(seconds: 7))
        #expect(editor.selectedSegment == nil)
    }

    @Test("undo and redo select nothing")
    func undoClearsSelection() {
        let editor = makeEditor(splitAt: [4])
        editor.selectSegment(1)
        editor.undo()
        #expect(editor.selectedSegment == nil)
    }
}

@Suite("Editor: trimming any segment")
@MainActor
struct EditorSegmentTrimTests {
    @Test("either edge of a segment can be moved")
    func edges() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.setStart(ofSegment: 1, to: Time(seconds: 4.5))
        editor.setEnd(ofSegment: 1, to: Time(seconds: 5.5))
        #expect(editor.segments == [range(0, 4), range(4.5, 5.5), range(6, 10)])
    }

    @Test("an edge moved into a cut takes it back, and stops at the segment beyond and at the ends of the source")
    func stopsAcrossACut() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.setEnd(ofSegment: 0, to: Time(seconds: 3))
        editor.setStart(ofSegment: 1, to: Time(seconds: 1))
        #expect(editor.segments == [range(0, 3), range(3, 6), range(6, 10)])
        editor.setEnd(ofSegment: 2, to: Time(seconds: 99))
        editor.setStart(ofSegment: 0, to: Time(seconds: -5))
        #expect(editor.segments == [range(0, 3), range(3, 6), range(6, 10)])
    }

    @Test("an edge moved into a segment it touches moves the split between them")
    func pushesATouchingNeighbour() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.setEnd(ofSegment: 0, to: Time(seconds: 5))
        #expect(editor.segments == [range(0, 5), range(5, 6), range(6, 10)])
        editor.setStart(ofSegment: 2, to: Time(seconds: 5.5))
        #expect(editor.segments == [range(0, 5), range(5, 5.5), range(5.5, 10)])
    }

    @Test("a pushed segment keeps one source frame")
    func pushedKeepsOneFrame() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.setEnd(ofSegment: 0, to: Time(seconds: 9))
        #expect(editor.segments == [range(0, 5.96), range(5.96, 6), range(6, 10)])
    }

    @Test("during a gesture an edge is worked out from where the gesture began, so dragging back restores a pushed segment")
    func gestureDragsBack() {
        let editor = makeEditor(splitAt: [4])
        editor.beginGesture()
        editor.setEnd(ofSegment: 0, to: Time(seconds: 7))
        #expect(editor.segments == [range(0, 7), range(7, 10)])
        editor.setEnd(ofSegment: 0, to: Time(seconds: 3))
        #expect(editor.segments == [range(0, 3), range(4, 10)])
        editor.endGesture()
        editor.undo()
        #expect(editor.segments == [range(0, 4), range(4, 10)])
    }

    @Test("during a gesture an edge that began beside a cut stops at the segment beyond it")
    func gestureStopsAfterACut() {
        let editor = makeEditor(splitAt: [4])
        editor.setEnd(ofSegment: 0, to: Time(seconds: 3))
        editor.beginGesture()
        editor.setEnd(ofSegment: 0, to: Time(seconds: 7))
        editor.endGesture()
        #expect(editor.segments == [range(0, 4), range(4, 10)])
    }

    @Test("an edge cannot pass the segment's other edge; one source frame always remains")
    func keepsOneFrame() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.setStart(ofSegment: 1, to: Time(seconds: 8))
        #expect(editor.segments[1] == range(5.96, 6))
        editor.undo()
        editor.setEnd(ofSegment: 1, to: Time(seconds: 0))
        #expect(editor.segments[1] == range(4, 4.04))
    }

    @Test("a segment that does not exist is left alone")
    func outOfRange() {
        let editor = makeEditor()
        editor.setStart(ofSegment: 3, to: Time(seconds: 2))
        editor.setEnd(ofSegment: -1, to: Time(seconds: 2))
        #expect(editor.segments == [range(0, 10)])
    }

    @Test("the trim start removes everything before it, across segments")
    func trimStartAcrossSegments() {
        let editor = makeEditor(splitAt: [2, 4, 6])
        editor.setTrimStart(Time(seconds: 5))
        #expect(editor.segments == [range(5, 6), range(6, 10)])
    }

    @Test("the trim end removes everything after it, across segments")
    func trimEndAcrossSegments() {
        let editor = makeEditor(splitAt: [2, 4, 6])
        editor.setTrimEnd(Time(seconds: 3))
        #expect(editor.segments == [range(0, 2), range(2, 3)])
    }

    @Test("a trim start or end inside a cut removes the segments beyond it and moves no edge")
    func trimInsideACut() {
        let editor = makeEditor(splitAt: [2, 4, 6])
        editor.selectSegment(1)
        editor.deleteSelectedSegment()
        editor.setTrimStart(Time(seconds: 3))
        #expect(editor.segments == [range(4, 6), range(6, 10)])
        editor.undo()
        editor.setTrimEnd(Time(seconds: 3))
        #expect(editor.segments == [range(0, 2)])
    }

    @Test("a trim that removes segments selects nothing")
    func trimClearsSelection() {
        let editor = makeEditor(splitAt: [2, 4])
        editor.selectSegment(2)
        editor.setTrimStart(Time(seconds: 3))
        #expect(editor.selectedSegment == nil)
    }
}

@Suite("Editor: stepping across cuts")
@MainActor
struct EditorSteppingTests {
    /// Keeps 0 to 4 and 6 to 10.
    private func makeCutEditor() -> Editor {
        let editor = makeEditor(splitAt: [4, 6])
        editor.selectSegment(1)
        editor.deleteSelectedSegment()
        return editor
    }

    @Test("a step forward into a cut lands on the start of the next segment")
    func forward() {
        let editor = makeCutEditor()
        editor.setPlayhead(Time(seconds: 4))
        editor.step(frames: 1)
        #expect(editor.playhead == Time(seconds: 6))
    }

    @Test("a step back into a cut lands on the end of the segment before it")
    func back() {
        let editor = makeCutEditor()
        editor.setPlayhead(Time(seconds: 6))
        editor.step(frames: -1)
        #expect(editor.playhead == Time(seconds: 4))
    }

    @Test("a step never leaves the kept part of the source")
    func staysInside() {
        let editor = makeEditor()
        editor.setTrimStart(Time(seconds: 2))
        editor.setTrimEnd(Time(seconds: 8))
        editor.setPlayhead(Time(seconds: 8))
        editor.step(frames: 5)
        #expect(editor.playhead == Time(seconds: 8))
        editor.setPlayhead(Time(seconds: 2))
        editor.step(frames: -5)
        #expect(editor.playhead == Time(seconds: 2))
    }
}
