// ABOUTME: Tests for Editor: adding, selecting, timing, placing, scaling and deleting zoom regions, each as one undo step.
// ABOUTME: Also covers the names these edits have as actions, and the viewport a dragged corner gives.

import MutoCore
import Testing

/// A 10 second source of 640 by 360 at 25 fps.
@MainActor
private func makeEditor(_ regions: [ZoomRegion] = []) -> Editor {
    Editor(
        source: SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25),
        project: Project(zoom: regions)
    )
}

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

private func region(_ start: Double, _ end: Double, scale: Double = 2, x: Double = 0.5, y: Double = 0.5) -> ZoomRegion {
    ZoomRegion(range: range(start, end), scale: scale, centerX: x, centerY: y)
}

@Suite("Editor: zoom regions")
@MainActor
struct EditorZoomTests {
    @Test("a region is added at the playhead, two seconds long at twice the size, centered, and is selected")
    func add() {
        let editor = makeEditor()
        editor.setPlayhead(Time(seconds: 3))
        editor.addZoom()
        #expect(editor.project.zoom == [region(3, 5)])
        #expect(editor.selectedZoom == 0)
        editor.undo()
        #expect(editor.project.zoom.isEmpty)
        #expect(editor.selectedZoom == nil)
    }

    @Test("a region can be added showing the whole crop, for a drag to make smaller")
    func addWhole() {
        let editor = makeEditor()
        editor.setPlayhead(Time(seconds: 3))
        editor.addZoom(scale: 1)
        #expect(editor.project.zoom == [region(3, 5, scale: 1)])
        #expect(editor.selectedZoom == 0)
    }

    @Test("a region that shows the whole crop is no zoom, and is dropped when asked; one that zooms is kept")
    func dropWhole() {
        let editor = makeEditor([region(1, 2), region(4, 6, scale: 1)])
        editor.selectZoom(1)
        editor.dropZoomShowingWholeCrop(0)
        #expect(editor.project.zoom.count == 2)
        editor.dropZoomShowingWholeCrop(1)
        #expect(editor.project.zoom == [region(1, 2)])
        #expect(editor.selectedZoom == nil)
        editor.dropZoomShowingWholeCrop(5)
        #expect(editor.project.zoom == [region(1, 2)])
    }

    @Test("a region begun at the whole crop and dragged back to it within one gesture leaves no undo step")
    func dragBackToWhole() {
        let editor = makeEditor()
        editor.beginGesture()
        editor.addZoom(scale: 1)
        editor.setZoomViewport(0, scale: 2, x: 0.3, y: 0.3)
        editor.setZoomViewport(0, scale: 1, x: 0.5, y: 0.5)
        editor.dropZoomShowingWholeCrop(0)
        editor.endGesture()
        #expect(editor.project.zoom.isEmpty)
        #expect(!editor.canUndo)
    }

    @Test("a region added before another, or near the end of the source, stops there")
    func addInGap() {
        let editor = makeEditor([region(4, 6)])
        editor.addZoom(at: Time(seconds: 3))
        editor.addZoom(at: Time(seconds: 9))
        #expect(editor.project.zoom.map(\.range) == [range(4, 6), range(3, 4), range(9, 10)])
    }

    @Test("adding where a region already is selects that region, and adding where there is no room does nothing")
    func addInside() {
        let editor = makeEditor([region(4, 6)])
        editor.addZoom(at: Time(seconds: 5))
        #expect(editor.project.zoom.count == 1)
        #expect(editor.selectedZoom == 0)
        editor.addZoom(at: Time(seconds: 10))
        #expect(editor.project.zoom.count == 1)
        #expect(!editor.canUndo)
    }

    @Test("selecting a region leaves no segment, cut or caption selected, and selecting one of those leaves no region")
    func select() {
        let editor = makeEditor([region(4, 6)])
        editor.selectSegment(0)
        editor.selectZoom(0)
        #expect(editor.selectedZoom == 0)
        #expect(editor.selectedSegment == nil)
        editor.selectSegment(0)
        #expect(editor.selectedZoom == nil)
        editor.selectZoom(0)
        editor.addCaption()
        #expect(editor.selectedZoom == nil)
        editor.selectZoom(3)
        #expect(editor.selectedZoom == nil)
        #expect(editor.selectedCaption == nil)
    }

    @Test("a region is moved whole, as far as the regions beside it and the ends of the source")
    func move() {
        let editor = makeEditor([region(1, 2), region(4, 6), region(7, 8)])
        editor.moveZoom(1, toStart: Time(seconds: 4.5))
        #expect(editor.project.zoom[1].range == range(4.5, 6.5))
        editor.moveZoom(1, toStart: Time(seconds: 9))
        #expect(editor.project.zoom[1].range == range(5, 7))
        editor.moveZoom(1, toStart: Time(seconds: 0))
        #expect(editor.project.zoom[1].range == range(2, 4))
        editor.moveZoom(0, toStart: Time(seconds: -3))
        #expect(editor.project.zoom[0].range == range(0, 1))
    }

    @Test("an end is moved as far as the region beside it, and never nearer the other end than one source frame")
    func ends() {
        let editor = makeEditor([region(1, 2), region(4, 6), region(7, 8)])
        editor.setZoomStart(1, to: Time(seconds: 0))
        #expect(editor.project.zoom[1].range == range(2, 6))
        editor.setZoomEnd(1, to: Time(seconds: 9))
        #expect(editor.project.zoom[1].range == range(2, 7))
        editor.setZoomEnd(1, to: Time(seconds: 0))
        #expect(editor.project.zoom[1].range == range(2, 2.04))
        editor.setZoomEnd(2, to: Time(seconds: 12))
        #expect(editor.project.zoom[2].range == range(7, 10))
    }

    @Test("the scale is kept from 1 to 10, and the center where the viewport stays inside the crop")
    func scaleAndCenter() {
        let editor = makeEditor([region(4, 6)])
        editor.setZoomCenter(0, x: 0.1, y: 0.9)
        #expect(editor.project.zoom[0] == region(4, 6, x: 0.25, y: 0.75))
        editor.setZoomScale(0, 4)
        #expect(editor.project.zoom[0] == region(4, 6, scale: 4, x: 0.25, y: 0.75))
        editor.setZoomScale(0, 1)
        #expect(editor.project.zoom[0] == region(4, 6, scale: 1, x: 0.5, y: 0.5))
        editor.setZoomScale(0, 40)
        #expect(editor.project.zoom[0].scale == 10)
        editor.setZoomViewport(0, scale: 5, x: 0, y: 0.5)
        #expect(editor.project.zoom[0] == region(4, 6, scale: 5, x: 0.1, y: 0.5))
    }

    @Test("the selected region is deleted by the delete action, as one undo step")
    func delete() {
        let editor = makeEditor([region(1, 2), region(4, 6)])
        editor.selectZoom(0)
        editor.deleteSelection()
        #expect(editor.project.zoom == [region(4, 6)])
        #expect(editor.selectedZoom == nil)
        editor.undo()
        #expect(editor.project.zoom.count == 2)
    }

    @Test("a drag undoes as one step")
    func gesture() {
        let editor = makeEditor([region(4, 6)])
        editor.beginGesture()
        editor.setZoomCenter(0, x: 0.3, y: 0.5)
        editor.setZoomCenter(0, x: 0.4, y: 0.6)
        editor.endGesture()
        editor.undo()
        #expect(editor.project.zoom == [region(4, 6)])
    }

    @Test("zoom actions are named in text, with an index before their values")
    func names() {
        #expect(EditorAction(name: "zoom-add", values: []) == .addZoom)
        #expect(EditorAction(name: "select-zoom", values: []) == .selectZoom(nil))
        #expect(EditorAction(name: "select-zoom", values: [1]) == .selectZoom(1))
        #expect(EditorAction(name: "zoom-move", values: [0, 2.5]) == .moveZoom(index: 0, Time(seconds: 2.5)))
        #expect(EditorAction(name: "zoom-start", values: [0, 1]) == .setZoomStart(index: 0, Time(seconds: 1)))
        #expect(EditorAction(name: "zoom-end", values: [0, 3]) == .setZoomEnd(index: 0, Time(seconds: 3)))
        #expect(EditorAction(name: "zoom-scale", values: [0, 3]) == .setZoomScale(index: 0, 3))
        #expect(EditorAction(name: "zoom-center", values: [0, 0.2, 0.3]) == .setZoomCenter(index: 0, x: 0.2, y: 0.3))
        #expect(EditorAction(name: "zoom-scale", values: [0.5, 3]) == nil)
    }

    @Test("actions reach the editor")
    func performed() {
        let editor = makeEditor()
        editor.perform(.addZoom)
        editor.perform(.setZoomScale(index: 0, 4))
        editor.perform(.setZoomCenter(index: 0, x: 0.5, y: 0.25))
        editor.perform(.moveZoom(index: 0, Time(seconds: 1)))
        editor.perform(.setZoomEnd(index: 0, Time(seconds: 4)))
        editor.perform(.setZoomStart(index: 0, Time(seconds: 2)))
        #expect(editor.project.zoom == [region(2, 4, scale: 4, x: 0.5, y: 0.25)])
        editor.perform(.setZoomViewport(index: 0, scale: 2, x: 0.5, y: 0.5))
        editor.perform(.selectZoom(nil))
        #expect(editor.project.zoom == [region(2, 4)])
        #expect(editor.selectedZoom == nil)
    }
}

@Suite("Zoom: dragging a corner of the viewport")
struct ZoomCornerTests {
    @Test("the opposite corner stays where it is, and the viewport keeps the crop's shape")
    func resize() {
        let smaller = ZoomAnchor(x: 0.25, y: 0.25, rightward: true, downward: true).place(draggedTowardX: 0.5, y: 0.45)
        #expect(smaller.scale == 4)
        #expect(smaller.x == 0.375)
        #expect(smaller.y == 0.375)
        let upLeft = ZoomAnchor(x: 0.75, y: 0.75, rightward: false, downward: false).place(draggedTowardX: 0.25, y: 0.6)
        #expect(upLeft.scale == 2)
        #expect(upLeft.x == 0.5)
        #expect(upLeft.y == 0.5)
    }

    @Test("it grows no further than the crop's edge, and shrinks no further than the largest scale")
    func limits() {
        let large = ZoomAnchor(x: 0.5, y: 0.2, rightward: true, downward: true).place(draggedTowardX: 2, y: 2)
        #expect(large.scale == 2)
        #expect(large.x == 0.75)
        #expect(large.y == 0.45)
        let small = ZoomAnchor(x: 0.5, y: 0.5, rightward: true, downward: true).place(draggedTowardX: 0.2, y: 0.2)
        #expect(small.scale == 10)
        #expect(abs(small.x - 0.55) < 1e-12)
    }
}
