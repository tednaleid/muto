// ABOUTME: Tests for Editor: the cuts of a source, selecting and restoring them, and joining segments.
// ABOUTME: Also covers where playback starts when the playhead is in a cut.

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

@Suite("Editor: cuts")
@MainActor
struct EditorCutTests {
    /// Segments 1 to 4 and 6 to 9, so there are cuts at 0 to 1, 4 to 6 and 9 to 10.
    private func makeCutEditor() -> Editor {
        let editor = makeEditor(splitAt: [4, 6])
        editor.selectSegment(1)
        editor.deleteSelectedSegment()
        editor.setStart(ofSegment: 0, to: Time(seconds: 1))
        editor.setEnd(ofSegment: 1, to: Time(seconds: 9))
        return editor
    }

    @Test("the cuts are the removed ranges of the source")
    func cuts() {
        #expect(makeCutEditor().cuts == [range(0, 1), range(4, 6), range(9, 10)])
        #expect(makeEditor(splitAt: [4]).cuts.isEmpty)
    }

    @Test("a cut or a segment is selected, never both")
    func selection() {
        let editor = makeCutEditor()
        editor.selectCut(1)
        #expect(editor.selectedCut == 1)
        editor.selectSegment(0)
        #expect(editor.selectedCut == nil)
        editor.selectCut(2)
        #expect(editor.selectedSegment == nil)
        editor.selectCut(7)
        #expect(editor.selectedCut == nil)
    }

    @Test("restoring a cut between two segments makes them one, and selects it")
    func restoreBetween() {
        let editor = makeCutEditor()
        editor.selectCut(1)
        editor.deleteSelection()
        #expect(editor.segments == [range(1, 9)])
        #expect(editor.selectedSegment == 0)
        #expect(editor.selectedCut == nil)
    }

    @Test("restoring a cut at either end of the source grows the segment beside it")
    func restoreEnds() {
        let editor = makeCutEditor()
        editor.selectCut(0)
        editor.restoreSelectedCut()
        editor.selectCut(1)
        editor.restoreSelectedCut()
        #expect(editor.segments == [range(0, 4), range(6, 10)])
    }

    @Test("joining two segments that touch removes the split between them")
    func join() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.joinSegment(0)
        #expect(editor.segments == [range(0, 6), range(6, 10)])
        editor.joinSegment(1)
        #expect(editor.segments == [range(0, 6), range(6, 10)])
    }

    @Test("with a segment selected, deleting the selection removes that segment")
    func deleteSelectionRemovesASegment() {
        let editor = makeEditor(splitAt: [4, 6])
        editor.selectSegment(1)
        editor.deleteSelection()
        #expect(editor.segments == [range(0, 4), range(6, 10)])
    }

    @Test("playback starts at the playhead, or from a cut at the start of the next segment, or failing that the first")
    func playbackStart() {
        let editor = makeCutEditor()
        editor.setPlayhead(Time(seconds: 2))
        #expect(editor.playbackStart == Time(seconds: 2))
        editor.setPlayhead(Time(seconds: 5))
        #expect(editor.playbackStart == Time(seconds: 6))
        editor.setPlayhead(Time(seconds: 9.5))
        #expect(editor.playbackStart == Time(seconds: 1))
    }
}
