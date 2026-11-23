// ABOUTME: Tests for dragging the crop rectangle: moving it, moving an edge or corner, and holding a shape.
// ABOUTME: The source frame is 640 by 360 and the rectangle starts at 100, 50 and measures 320 by 180.

import MutoCore
import Testing

@Suite("Crop drag")
struct CropDragTests {
    private let frame = PixelSize(width: 640, height: 360)
    private let start = PixelRect(x: 100, y: 50, width: 320, height: 180)

    private func drag(_ handle: CropHandle, aspect: Double? = nil) -> CropDrag {
        CropDrag(start: start, handle: handle, frame: frame, aspect: aspect)
    }

    @Test("dragging the body moves the rectangle, and it stops at the edge of the frame")
    func body() {
        #expect(drag(.body).rect(movedBy: 50, 20) == PixelRect(x: 150, y: 70, width: 320, height: 180))
        #expect(drag(.body).rect(movedBy: 1000, -1000) == PixelRect(x: 320, y: 0, width: 320, height: 180))
    }

    @Test("dragging an edge moves that edge alone, as far as the frame")
    func edge() {
        #expect(drag(.right).rect(movedBy: 40, 99) == PixelRect(x: 100, y: 50, width: 360, height: 180))
        #expect(drag(.right).rect(movedBy: 1000, 0) == PixelRect(x: 100, y: 50, width: 540, height: 180))
        #expect(drag(.left).rect(movedBy: -200, 0) == PixelRect(x: 0, y: 50, width: 420, height: 180))
        #expect(drag(.bottom).rect(movedBy: 0, 30) == PixelRect(x: 100, y: 50, width: 320, height: 210))
    }

    @Test("dragging a corner moves two edges, and no side gets shorter than the least")
    func corner() {
        #expect(drag(.topLeft).rect(movedBy: 20, 10) == PixelRect(x: 120, y: 60, width: 300, height: 170))
        #expect(drag(.topLeft).rect(movedBy: 1000, 1000) == PixelRect(x: 404, y: 214, width: 16, height: 16))
    }

    @Test("with a shape held, a corner keeps the opposite corner where it is")
    func lockedCorner() {
        #expect(drag(.bottomRight, aspect: 16.0 / 9).rect(movedBy: 160, 0) == PixelRect(x: 100, y: 50, width: 480, height: 270))
        #expect(drag(.bottomRight, aspect: 16.0 / 9).rect(movedBy: 1000, 0) == PixelRect(x: 100, y: 50, width: 540, height: 304))
        // The larger of the two movements is followed.
        #expect(drag(.topLeft, aspect: 16.0 / 9).rect(movedBy: 0, -90) == PixelRect(x: 11, y: 0, width: 409, height: 230))
    }

    @Test("with a shape held, an edge grows the other side about its middle, as far as the frame allows")
    func lockedEdge() {
        #expect(drag(.right, aspect: 1).rect(movedBy: 0, 0) == PixelRect(x: 100, y: 0, width: 280, height: 280))
        #expect(drag(.top, aspect: 16.0 / 9).rect(movedBy: 0, -18) == PixelRect(x: 84, y: 32, width: 352, height: 198))
    }

    @Test("a rectangle is fitted to a shape inside itself, about its middle")
    func fitted() {
        #expect(start.fitted(toAspect: 1) == PixelRect(x: 170, y: 50, width: 180, height: 180))
        #expect(start.fitted(toAspect: 16.0 / 9) == start)
        #expect(start.fitted(toAspect: 4) == PixelRect(x: 100, y: 100, width: 320, height: 80))
    }

    @Test("a point near an edge or corner takes hold of it, a point inside takes the body, and a point outside nothing")
    func handles() {
        #expect(cropHandle(atX: 102, y: 52, of: start, reach: 10) == .topLeft)
        #expect(cropHandle(atX: 260, y: 45, of: start, reach: 10) == .top)
        #expect(cropHandle(atX: 425, y: 140, of: start, reach: 10) == .right)
        #expect(cropHandle(atX: 418, y: 233, of: start, reach: 10) == .bottomRight)
        #expect(cropHandle(atX: 260, y: 140, of: start, reach: 10) == .body)
        #expect(cropHandle(atX: 50, y: 20, of: start, reach: 10) == nil)
    }
}
