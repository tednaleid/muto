// ABOUTME: Tests for zoom regions: the viewport they give at each source time, their validation, and planning with them.
// ABOUTME: Rule numbers refer to "Semantics" in docs/PROJECT_FORMAT.md.

import MutoCore
import Testing

private func region(_ start: Double, _ end: Double, scale: Double = 2, x: Double = 0.5, y: Double = 0.5, ease: Double = 0.4) -> ZoomRegion {
    ZoomRegion(range: TimeRange(start: Time(seconds: start), end: Time(seconds: end)), scale: scale, centerX: x, centerY: y, ease: ease)
}

private let video = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25)
private let wholeFrame = PixelRect(x: 0, y: 0, width: 640, height: 360)

private func viewport(_ regions: [ZoomRegion], at seconds: Double, frame: PixelRect = wholeFrame) -> Viewport? {
    PlannedZoom(frame: frame, regions: regions).viewport(at: Time(seconds: seconds))
}

private func isClose(_ viewport: Viewport?, _ expected: Viewport) -> Bool {
    guard let viewport else { return false }
    return abs(viewport.x - expected.x) < 1e-6 && abs(viewport.y - expected.y) < 1e-6
        && abs(viewport.width - expected.width) < 1e-6 && abs(viewport.height - expected.height) < 1e-6
}

@Suite("Zoom: a region's viewport (rule 15)")
struct ZoomViewportTests {
    @Test("the viewport is the crop's size divided by the scale, centered at the region's center")
    func centered() {
        #expect(region(1, 5, scale: 2).viewport(in: wholeFrame) == Viewport(x: 160, y: 90, width: 320, height: 180))
        #expect(region(1, 5, scale: 4, x: 0.25, y: 0.5).viewport(in: wholeFrame) == Viewport(x: 80, y: 135, width: 160, height: 90))
    }

    @Test("it is measured from the crop's corner, in source pixels")
    func insideCrop() {
        let crop = PixelRect(x: 100, y: 40, width: 400, height: 200)
        #expect(region(1, 5, scale: 2).viewport(in: crop) == Viewport(x: 200, y: 90, width: 200, height: 100))
    }

    @Test("a viewport is given as fractions of the crop it is in")
    func fractions() {
        let crop = PixelRect(x: 100, y: 40, width: 400, height: 200)
        #expect(Viewport(x: 200, y: 90, width: 200, height: 100).asFractions(of: crop) == Viewport(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
    }

    @Test("a viewport that would leave the crop is moved the least distance that brings it inside")
    func shifted() {
        #expect(region(1, 5, scale: 2, x: 0, y: 1).viewport(in: wholeFrame) == Viewport(x: 0, y: 180, width: 320, height: 180))
        #expect(region(1, 5, scale: 2, x: 0.9, y: 0.1).viewport(in: wholeFrame) == Viewport(x: 320, y: 0, width: 320, height: 180))
    }
}

@Suite("Zoom: the viewport over time (rules 16 to 19)")
struct ZoomOverTimeTests {
    private let target = Viewport(x: 160, y: 90, width: 320, height: 180)

    @Test("outside every region the viewport is the whole crop")
    func outside() {
        #expect(viewport([region(2, 6)], at: 1) == nil)
        #expect(viewport([region(2, 6)], at: 6) == nil)
        #expect(viewport([], at: 3) == nil)
    }

    @Test("a region at scale 1 shows the whole crop")
    func scaleOne() {
        #expect(viewport([region(2, 6, scale: 1)], at: 4) == nil)
    }

    @Test("between its transitions a region holds its viewport")
    func held() {
        #expect(viewport([region(2, 6)], at: 2.4) == target)
        #expect(viewport([region(2, 6)], at: 4) == target)
        #expect(isClose(viewport([region(2, 6)], at: 5.6), target))
    }

    @Test("it eases in from the whole crop and back out to it, by smoothstep on the center and size together")
    func eases() {
        // Halfway through a transition smoothstep is one half, and a quarter of the way it is 0.15625.
        #expect(isClose(viewport([region(2, 6)], at: 2.2), Viewport(x: 80, y: 45, width: 480, height: 270)))
        #expect(isClose(viewport([region(2, 6)], at: 5.8), Viewport(x: 80, y: 45, width: 480, height: 270)))
        #expect(isClose(viewport([region(2, 6)], at: 2.1), Viewport(x: 25, y: 14.0625, width: 590, height: 331.875)))
        #expect(viewport([region(2, 6)], at: 2) == nil)
    }

    @Test("when the region is shorter than its two transitions, each takes half of it")
    func shortRegion() {
        let short = [region(2, 2.4)]
        #expect(isClose(viewport(short, at: 2.1), Viewport(x: 80, y: 45, width: 480, height: 270)))
        #expect(isClose(viewport(short, at: 2.2), target))
        #expect(isClose(viewport(short, at: 2.3), Viewport(x: 80, y: 45, width: 480, height: 270)))
    }

    @Test("a region with no ease changes at once")
    func noEase() {
        #expect(viewport([region(2, 6, ease: 0)], at: 2) == target)
        #expect(isClose(viewport([region(2, 6, ease: 0)], at: 5.999), target))
    }

    @Test("a region that begins where another ends is eased into from that one's viewport, which does not ease out (rule 17)")
    func adjacent() {
        let left = Viewport(x: 0, y: 90, width: 320, height: 180)
        let right = Viewport(x: 320, y: 90, width: 320, height: 180)
        let regions = [region(2, 4, x: 0), region(4, 6, x: 1)]
        #expect(isClose(viewport(regions, at: 3.9), left))
        #expect(viewport(regions, at: 4) == left)
        #expect(isClose(viewport(regions, at: 4.2), Viewport(x: 160, y: 90, width: 320, height: 180)))
        #expect(isClose(viewport(regions, at: 4.4), right))
        #expect(isClose(viewport(regions, at: 5.8), Viewport(x: 160, y: 45, width: 480, height: 270)))
    }

    @Test("regions given out of order are read in order of time")
    func unordered() {
        let regions = [region(4, 6, x: 1), region(2, 4, x: 0)]
        #expect(isClose(viewport(regions, at: 4.2), Viewport(x: 160, y: 90, width: 320, height: 180)))
    }
}

@Suite("Zoom: validation and planning (rules 19 and 20)")
struct ZoomPlanTests {
    private func problems(_ regions: [ZoomRegion], width: Int? = nil) -> [Problem] {
        validate(Project(width: width, zoom: regions), source: video, timing: .gif)
    }

    @Test("regions that suit the source have no problems")
    func valid() {
        #expect(problems([region(1, 2), region(2, 4), region(6, 8, scale: 1)], width: 320).isEmpty)
    }

    @Test("an empty range, a scale under 1, a center outside the crop and a negative ease are errors")
    func errors() {
        #expect(problems([region(3, 3, scale: 1)]) == [Problem(severity: .error, keyPath: "zoom[0]", message: "the end must be after the start")])
        #expect(problems([region(1, 2, scale: 0.5)]) == [Problem(severity: .error, keyPath: "zoom[0].scale", message: "must be 1 or more")])
        #expect(problems([region(1, 2, scale: 1, x: 1.2)]) == [
            Problem(severity: .error, keyPath: "zoom[0].center", message: "must be from 0 to 1 in x and in y")
        ])
        #expect(problems([region(1, 2, scale: 1, ease: -1)]) == [Problem(severity: .error, keyPath: "zoom[0].ease", message: "must be 0 or more")])
    }

    @Test("regions that overlap are an error on the later one")
    func overlap() {
        #expect(problems([region(3, 6, scale: 1), region(1, 4, scale: 1)]) == [
            Problem(severity: .error, keyPath: "zoom[0]", message: "overlaps the zoom region before it")
        ])
    }

    @Test("a region outside the source is a warning")
    func outsideSource() {
        #expect(problems([region(12, 14, scale: 1)]) == [
            Problem(severity: .warning, keyPath: "zoom[0]", message: "lies outside the source and is never shown")
        ])
    }

    @Test("a viewport with fewer pixels than the output is a warning, since it is enlarged")
    func enlarged() {
        #expect(problems([region(1, 2, scale: 2)]) == [
            Problem(severity: .warning, keyPath: "zoom[0].scale", message: "enlarges 320 source pixels to 640, so its frames are soft")
        ])
        #expect(problems([region(1, 2, scale: 2)], width: 320).isEmpty)
    }

    @Test("the plan carries the regions in order of time with the frame they are in, and none when the project has none")
    func planned() throws {
        let crop = PixelRect(x: 100, y: 40, width: 400, height: 200)
        let regions = [region(4, 6, scale: 1), region(1, 2, scale: 1)]
        #expect(try plan(Project(crop: crop, zoom: regions), source: video, timing: .gif).zoom == PlannedZoom(frame: crop, regions: regions.reversed()))
        #expect(try plan(Project(zoom: regions), source: video, timing: .gif).zoom?.frame == wholeFrame)
        #expect(try plan(Project(crop: crop), source: video, timing: .gif).zoom == nil)
    }

    @Test("a region spanning a cut is evaluated at each frame's source time, as anywhere else (rule 19)")
    func acrossCut() throws {
        let project = Project(
            segments: [TimeRange(start: Time(seconds: 0), end: Time(seconds: 3)), TimeRange(start: Time(seconds: 5), end: Time(seconds: 8))],
            width: 320, zoom: [region(2, 6)]
        )
        let plan = try plan(project, source: video, timing: .gif)
        let last = plan.frames[plan.frameIndex(forSourceTime: Time(seconds: 2.96))].sourceTime
        let next = plan.frames[plan.frameIndex(forSourceTime: Time(seconds: 5))].sourceTime
        #expect(plan.zoom?.viewport(at: last) == Viewport(x: 160, y: 90, width: 320, height: 180))
        #expect(plan.zoom?.viewport(at: next) == Viewport(x: 160, y: 90, width: 320, height: 180))
    }
}

/// Gives frames filled with one value, and records the sizes asked for and the parts resampled.
private final class ResamplingRenderer: FrameRenderer, @unchecked Sendable {
    let info = video
    private(set) var sizes: [PixelSize] = []
    private(set) var parts: [Viewport] = []

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        sizes.append(size)
        return PixelBuffer(size: size, bytes: Array(repeating: 1, count: size.pixelCount * 4))!
    }

    func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        frame
    }

    func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        parts.append(part)
        return PixelBuffer(size: size, bytes: Array(repeating: 2, count: size.pixelCount * 4))!
    }
}

@Suite("Zoom: reading frames")
struct ZoomRenderTests {
    private let half = PixelSize(width: 320, height: 180)

    @Test("every frame is read at one size, large enough for the tightest viewport, and its viewport is resampled to the size asked for")
    func zoomedFrame() async throws {
        let renderer = ResamplingRenderer()
        let zoomed = renderer.zoomed(by: PlannedZoom(frame: wholeFrame, regions: [region(2, 6)]))
        let inside = try await zoomed.frame(at: Time(seconds: 4), size: half)
        let outside = try await zoomed.frame(at: Time(seconds: 8), size: half)
        #expect(renderer.sizes == [PixelSize(width: 640, height: 360), PixelSize(width: 640, height: 360)])
        #expect(renderer.parts == [Viewport(x: 160, y: 90, width: 320, height: 180), Viewport(x: 0, y: 0, width: 640, height: 360)])
        #expect(inside.size == half)
        #expect(outside.size == half)
    }

    @Test("frames are never read larger than the source unless the output is")
    func readSize() async throws {
        let renderer = ResamplingRenderer()
        let zoomed = renderer.zoomed(by: PlannedZoom(frame: wholeFrame, regions: [region(2, 6, scale: 4)]))
        _ = try await zoomed.frame(at: Time(seconds: 4), size: half)
        _ = try await zoomed.frame(at: Time(seconds: 4), size: PixelSize(width: 80, height: 45))
        _ = try await zoomed.frame(at: Time(seconds: 4), size: PixelSize(width: 1280, height: 720))
        #expect(renderer.sizes == [PixelSize(width: 640, height: 360), PixelSize(width: 320, height: 180), PixelSize(width: 1280, height: 720)])
        #expect(renderer.parts[1] == Viewport(x: 120, y: 67.5, width: 80, height: 45))
    }

    @Test("the viewport is found inside the crop, which is cut from the frame first")
    func insideCrop() async throws {
        let renderer = ResamplingRenderer()
        let crop = PixelRect(x: 320, y: 180, width: 320, height: 180)
        let zoomed = renderer.zoomed(by: PlannedZoom(frame: crop, regions: [region(2, 6)]))
        _ = try await zoomed.frame(at: Time(seconds: 4), size: PixelSize(width: 160, height: 90))
        #expect(zoomed.info.pixelSize == crop.size)
        #expect(renderer.sizes == [PixelSize(width: 640, height: 360)])
        #expect(renderer.parts == [Viewport(x: 80, y: 45, width: 160, height: 90)])
    }

    @Test("a reader of frames in order reads at the same one size")
    func sequential() async throws {
        let renderer = ResamplingRenderer()
        let reader = renderer.zoomed(by: PlannedZoom(frame: wholeFrame, regions: [region(2, 6)])).makeSequentialReader()
        _ = try await reader.frame(at: Time(seconds: 1), size: half)
        _ = try await reader.frame(at: Time(seconds: 2.2), size: half)
        #expect(renderer.sizes == [PixelSize(width: 640, height: 360), PixelSize(width: 640, height: 360)])
        #expect(renderer.parts.count == 2)
    }

    @Test("a plan with no zoom regions is read as it was, and one with them through its viewports")
    func composed() async throws {
        let renderer = ResamplingRenderer()
        _ = try await renderer.composed(for: try plan(Project(width: 320), source: video, timing: .gif)).frame(at: .zero, size: half)
        #expect(renderer.parts.isEmpty)
        _ = try await renderer.composed(for: try plan(Project(width: 320, zoom: [region(2, 6)]), source: video, timing: .gif))
            .frame(at: Time(seconds: 4), size: half)
        #expect(renderer.parts == [Viewport(x: 160, y: 90, width: 320, height: 180)])
    }
}
