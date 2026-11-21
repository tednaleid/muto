// ABOUTME: Tests for the size at which the preview shows a source frame.
// ABOUTME: One source pixel per screen pixel when that fits, and smaller with the same shape when it does not.

import MutoCore
import Testing

@Suite("Preview fit")
struct PreviewFitTests {
    private let source = PixelSize(width: 1600, height: 1200)

    @Test("a frame that fits shows one source pixel per screen pixel")
    func native() {
        let size = PreviewFit.pointSize(of: source, displayScale: 2, limit: PointSize(width: 1000, height: 900))
        #expect(size == PointSize(width: 800, height: 600))
    }

    @Test("a frame too large for the limit is scaled down and keeps its shape")
    func limited() {
        let size = PreviewFit.pointSize(of: source, displayScale: 1, limit: PointSize(width: 1200, height: 600))
        #expect(size == PointSize(width: 800, height: 600))
    }

    @Test("the scale shown is screen pixels per source pixel of the frame fitted into the area")
    func shownScale() {
        #expect(PreviewFit.scale(of: source, shownIn: PointSize(width: 400, height: 600), displayScale: 2) == 0.5)
        #expect(PreviewFit.scale(of: source, shownIn: PointSize(width: 800, height: 600), displayScale: 2) == 1)
    }

    @Test("a frame or an area with no size has no scale")
    func degenerate() {
        #expect(PreviewFit.scale(of: PixelSize(width: 0, height: 0), shownIn: PointSize(width: 400, height: 600), displayScale: 2) == 0)
        #expect(PreviewFit.scale(of: source, shownIn: PointSize(width: 0, height: 0), displayScale: 2) == 0)
    }
}
