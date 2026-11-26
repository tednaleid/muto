// ABOUTME: Tests for Editor: adding captions read from elsewhere, and selecting every caption at once.
// ABOUTME: Also covers the name selecting every caption has as an action.

import MutoCore
import Testing

/// A 10 second source of 640 by 360 at 25 fps.
@MainActor
private func makeEditor() -> Editor {
    Editor(source: SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25))
}

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

@Suite("Editor: imported captions")
@MainActor
struct EditorCaptionImportTests {
    @Test("imported captions are added after those already there, as one undo step, and are selected")
    func importCaptions() {
        let editor = makeEditor()
        editor.addCaption()
        editor.importCaptions([Caption(text: "One", range: range(1, 2)), Caption(text: "Two", range: range(3, 4))])
        #expect(editor.project.captions.map(\.text) == ["Caption", "One", "Two"])
        #expect(editor.selectedCaptions == [1, 2])
        #expect(editor.selectedCaption == 1)
        editor.undo()
        #expect(editor.project.captions.map(\.text) == ["Caption"])
    }

    @Test("an imported caption that starts after the source ends is left out, and one that runs past its end stops there")
    func importPastEnd() {
        let editor = makeEditor()
        editor.importCaptions([Caption(text: "One", range: range(9, 12)), Caption(text: "Two", range: range(10, 11))])
        #expect(editor.project.captions == [Caption(text: "One", range: range(9, 10))])
    }

    @Test("importing no captions changes nothing")
    func importNothing() {
        let editor = makeEditor()
        editor.importCaptions([])
        #expect(!editor.canUndo)
        #expect(editor.selectedCaption == nil)
    }

    @Test("every caption can be selected at once, and a size then changes for all of them")
    func selectAll() {
        let editor = makeEditor()
        editor.addCaption()
        editor.addCaption()
        editor.addCaption()
        editor.selectSegment(0)
        editor.selectAllCaptions()
        #expect(editor.selectedCaptions == [0, 1, 2])
        #expect(editor.selectedSegment == nil)
        editor.setCaptionSize(0.2, for: .selected)
        #expect(editor.project.captions.map(\.size) == [0.2, 0.2, 0.2])
        #expect(EditorAction(name: "caption-select-all", values: []) == .selectAllCaptions)
    }

    @Test("selecting every caption selects nothing when there are none")
    func selectAllOfNone() {
        let editor = makeEditor()
        editor.selectAllCaptions()
        #expect(editor.selectedCaption == nil)
    }
}
