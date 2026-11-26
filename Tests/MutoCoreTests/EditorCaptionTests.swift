// ABOUTME: Tests for Editor: adding, selecting, timing, placing, styling and deleting captions, each as one undo step.
// ABOUTME: Also covers the names these edits have as actions.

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

@Suite("Editor: captions")
@MainActor
struct EditorCaptionTests {
    @Test("a caption is added at the playhead, two seconds long, and is selected")
    func add() {
        let editor = makeEditor()
        editor.setPlayhead(Time(seconds: 3))
        editor.addCaption()
        #expect(editor.project.captions == [Caption(text: "Caption", range: range(3, 5))])
        #expect(editor.selectedCaption == 0)
        editor.undo()
        #expect(editor.project.captions.isEmpty)
        #expect(editor.selectedCaption == nil)
    }

    @Test("a caption added near the end of the source is moved back to fit")
    func addNearEnd() {
        let editor = makeEditor()
        editor.addCaption(at: Time(seconds: 9.5))
        #expect(editor.project.captions.map(\.range) == [range(8, 10)])
    }

    @Test("a caption added at a place in the frame keeps that place as its own")
    func addAtPlace() {
        let editor = makeEditor()
        editor.addCaption(x: 0.25, y: 1.4)
        #expect(editor.project.captions.first?.x == 0.25)
        #expect(editor.project.captions.first?.y == 1)
    }

    @Test("a caption, a segment and a cut are never selected together")
    func selection() {
        let editor = makeEditor()
        editor.addCaption()
        editor.selectSegment(0)
        #expect(editor.selectedCaption == nil)
        editor.selectCaption(0)
        #expect(editor.selectedSegment == nil)
        #expect(editor.selectedCaption == 0)
        editor.selectCaption(5)
        #expect(editor.selectedCaption == nil)
    }

    @Test("text typed during one gesture is one undo step")
    func text() {
        let editor = makeEditor()
        editor.addCaption()
        editor.beginGesture()
        editor.setCaptionText(0, "H")
        editor.setCaptionText(0, "Hi")
        editor.endGesture()
        #expect(editor.project.captions.first?.text == "Hi")
        editor.undo()
        #expect(editor.project.captions.first?.text == "Caption")
    }

    @Test("moving a caption keeps its length and stays inside the source")
    func move() {
        let editor = makeEditor()
        editor.addCaption(at: Time(seconds: 3))
        editor.moveCaption(0, toStart: Time(seconds: 6))
        #expect(editor.project.captions.first?.range == range(6, 8))
        editor.moveCaption(0, toStart: Time(seconds: 9.5))
        #expect(editor.project.captions.first?.range == range(8, 10))
        editor.moveCaption(0, toStart: Time(seconds: -1))
        #expect(editor.project.captions.first?.range == range(0, 2))
    }

    @Test("an end of a caption moves no nearer than one source frame to the other, and stays inside the source")
    func ends() {
        let editor = makeEditor()
        editor.addCaption(at: Time(seconds: 3))
        editor.setCaptionStart(0, to: Time(seconds: 1))
        #expect(editor.project.captions.first?.range == range(1, 5))
        editor.setCaptionStart(0, to: Time(seconds: 7))
        #expect(editor.project.captions.first?.range == range(4.96, 5))
        editor.setCaptionEnd(0, to: Time(seconds: 12))
        #expect(editor.project.captions.first?.range == range(4.96, 10))
        editor.setCaptionEnd(0, to: Time(seconds: 0))
        #expect(editor.project.captions.first?.range == range(4.96, 5))
    }

    @Test("a place, size or colour set for one caption is that caption's own")
    func ownStyle() {
        let editor = makeEditor()
        editor.addCaption()
        editor.addCaption()
        editor.setCaptionPosition(x: 0.2, y: -3, for: .caption(1))
        editor.setCaptionSize(0.9, for: .caption(1))
        editor.setCaptionColor("#FF0000", for: .caption(1))
        editor.setCaptionColor("red", for: .caption(1))
        #expect(editor.project.captions[1] == Caption(text: "Caption", range: range(0, 2), x: 0.2, y: 0, size: 0.5, color: "#FF0000"))
        #expect(editor.project.captions[0] == Caption(text: "Caption", range: range(0, 2)))
        #expect(editor.project.captionStyle == CaptionStyle())
    }

    @Test("a place, size or colour set for all captions becomes the caption style, and no caption keeps its own")
    func sharedStyle() {
        let editor = makeEditor()
        editor.addCaption(x: 0.1, y: 0.1)
        editor.setCaptionSize(0.2, for: .caption(0))
        editor.setCaptionPosition(x: 0.5, y: 0.2, for: .all)
        editor.setCaptionSize(0.01, for: .all)
        editor.setCaptionColor("#00FF00", for: .all)
        #expect(editor.project.captionStyle == CaptionStyle(x: 0.5, y: 0.2, size: 0.02, color: "#00FF00"))
        #expect(editor.project.captions == [Caption(text: "Caption", range: range(0, 2))])
    }

    @Test("deleting the selection removes the selected caption")
    func delete() {
        let editor = makeEditor()
        editor.addCaption()
        editor.addCaption(at: Time(seconds: 5))
        editor.selectCaption(0)
        editor.deleteSelection()
        #expect(editor.project.captions.map(\.range) == [range(5, 7)])
        #expect(editor.selectedCaption == nil)
        #expect(editor.segments.count == 1)
    }

    @Test("caption edits have names as actions")
    func actions() {
        #expect(EditorAction(name: "caption-add", values: []) == .addCaption)
        #expect(EditorAction(name: "select-caption", values: [1]) == .selectCaption(1))
        #expect(EditorAction(name: "select-caption", values: []) == .selectCaption(nil))
        #expect(EditorAction(name: "caption-move", values: [0, 2.5]) == .moveCaption(index: 0, Time(seconds: 2.5)))
        #expect(EditorAction(name: "caption-start", values: [0, 1]) == .setCaptionStart(index: 0, Time(seconds: 1)))
        #expect(EditorAction(name: "caption-end", values: [0, 4]) == .setCaptionEnd(index: 0, Time(seconds: 4)))
        #expect(EditorAction(name: "caption-position", values: [1, 0.5, 0.2]) == .setCaptionPosition(.caption(1), x: 0.5, y: 0.2))
        #expect(EditorAction(name: "caption-size", values: [1, 0.1]) == .setCaptionSize(.caption(1), 0.1))
        #expect(EditorAction(name: "caption-style-position", values: [0.5, 0.2]) == .setCaptionPosition(.all, x: 0.5, y: 0.2))
        #expect(EditorAction(name: "caption-style-size", values: [0.1]) == .setCaptionSize(.all, 0.1))
        #expect(EditorAction(name: "caption-move", values: [0.5, 2]) == nil)
    }

    @Test("an action performs its edit")
    func performed() {
        let editor = makeEditor()
        editor.perform(.addCaption)
        editor.perform(.setCaptionText(index: 0, "Hello"))
        editor.perform(.moveCaption(index: 0, Time(seconds: 4)))
        editor.perform(.setCaptionColor(.all, "#FFFF00"))
        #expect(editor.project.captions == [Caption(text: "Hello", range: range(4, 6))])
        #expect(editor.project.captionStyle.color == "#FFFF00")
    }

    @Test("a caption added to the selection is selected with the others, and taken from it by the same step")
    func toggled() {
        let editor = makeEditor()
        editor.addCaption()
        editor.addCaption()
        editor.addCaption()
        editor.selectCaption(0)
        editor.toggleCaptionSelection(2)
        #expect(editor.selectedCaptions == [0, 2])
        #expect(editor.selectedCaption == 2)
        editor.toggleCaptionSelection(2)
        #expect(editor.selectedCaptions == [0])
        #expect(editor.selectedCaption == 0)
        editor.toggleCaptionSelection(0)
        #expect(editor.selectedCaptions.isEmpty)
        #expect(editor.selectedCaption == nil)
        editor.toggleCaptionSelection(7)
        #expect(editor.selectedCaptions.isEmpty)
    }

    @Test("selecting one caption, a segment or nothing leaves no others selected")
    func selectionReplaced() {
        let editor = makeEditor()
        editor.addCaption()
        editor.addCaption()
        editor.toggleCaptionSelection(0)
        #expect(editor.selectedCaptions == [0, 1])
        editor.selectCaption(1)
        #expect(editor.selectedCaptions == [1])
        editor.toggleCaptionSelection(0)
        editor.selectSegment(0)
        #expect(editor.selectedCaptions.isEmpty)
    }

    @Test("a size or colour set for the selection is each selected caption's own, as one undo step")
    func selectionStyle() {
        let editor = makeEditor()
        editor.addCaption()
        editor.addCaption()
        editor.addCaption()
        editor.selectCaption(0)
        editor.toggleCaptionSelection(2)
        editor.setCaptionSize(0.2, for: .selected)
        editor.setCaptionColor("#000000", for: .selected)
        #expect(editor.project.captions.map(\.size) == [0.2, nil, 0.2])
        #expect(editor.project.captions.map(\.color) == ["#000000", nil, "#000000"])
        editor.undo()
        #expect(editor.project.captions.map(\.color) == [nil, nil, nil])
        #expect(editor.project.captions.map(\.size) == [0.2, nil, 0.2])
    }

    @Test("deleting the selection removes every selected caption as one undo step")
    func deleteSeveral() {
        let editor = makeEditor()
        editor.addCaption(at: Time(seconds: 0))
        editor.addCaption(at: Time(seconds: 3))
        editor.addCaption(at: Time(seconds: 6))
        editor.selectCaption(0)
        editor.toggleCaptionSelection(2)
        editor.deleteSelection()
        #expect(editor.project.captions.map(\.range) == [range(3, 5)])
        #expect(editor.selectedCaptions.isEmpty)
        editor.undo()
        #expect(editor.project.captions.count == 3)
    }

    @Test("a new caption has the size and colour of the caption last selected")
    func addLikeLast() {
        let editor = makeEditor()
        editor.addCaption()
        editor.addCaption()
        editor.setCaptionSize(0.2, for: .caption(0))
        editor.setCaptionColor("#FFE000", for: .caption(0))
        editor.setCaptionPosition(x: 0.2, y: 0.2, for: .caption(0))
        editor.selectCaption(0)
        editor.selectSegment(0)
        editor.addCaption()
        #expect(editor.project.captions[2] == Caption(text: "Caption", range: range(0, 2), size: 0.2, color: "#FFE000"))
    }

    @Test("a new caption is plain when the caption last selected has been deleted")
    func addAfterDelete() {
        let editor = makeEditor()
        editor.addCaption()
        editor.setCaptionSize(0.2, for: .caption(0))
        editor.deleteCaption(0)
        editor.addCaption()
        #expect(editor.project.captions == [Caption(text: "Caption", range: range(0, 2))])
    }

    @Test("adding a caption to the selection has a name as an action")
    func toggleAction() {
        #expect(EditorAction(name: "caption-toggle", values: [1]) == .toggleCaptionSelection(1))
    }
}
