// ABOUTME: Tests for the planner's output size rule: width, height or scale applied to the frame's size.
// ABOUTME: Rule numbers refer to "Semantics" in docs/PROJECT_FORMAT.md.

import MutoCore
import Testing

private func video(width: Int = 640, height: Int = 360) -> SourceInfo {
    SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: width, height: height), nominalFrameRate: 25)
}

private func size(_ width: Int, _ height: Int) -> PixelSize {
    PixelSize(width: width, height: height)
}

private func errors(_ project: Project, source: SourceInfo = video()) -> [String] {
    validate(project, source: source, timing: .gif).filter { $0.severity == .error }.map(\.keyPath)
}

@Suite("Planner: output size (rule 14)")
struct OutputSizeTests {
    @Test("with no size settings the output is the size of the source frame")
    func unchanged() throws {
        #expect(try plan(Project(), source: video(), timing: .gif).outputSize == size(640, 360))
    }

    @Test("a width alone gives the height from the frame's shape, rounded to the nearest pixel")
    func widthAlone() throws {
        #expect(try plan(Project(width: 320), source: video(), timing: .gif).outputSize == size(320, 180))
        #expect(try plan(Project(width: 100), source: video(), timing: .gif).outputSize == size(100, 56))
    }

    @Test("a height alone gives the width from the frame's shape")
    func heightAlone() throws {
        #expect(try plan(Project(height: 90), source: video(), timing: .gif).outputSize == size(160, 90))
    }

    @Test("a width and height that match the frame's shape within one pixel are used as given")
    func both() throws {
        #expect(try plan(Project(width: 100, height: 57), source: video(), timing: .gif).outputSize == size(100, 57))
    }

    @Test("a width and height of another shape are an error")
    func stretched() {
        #expect(errors(Project(width: 320, height: 320)) == ["export.height"])
    }

    @Test("a scale multiplies the frame's size")
    func scale() throws {
        #expect(try plan(Project(scale: 0.5), source: video(), timing: .gif).outputSize == size(320, 180))
        #expect(try plan(Project(scale: 0.333), source: video(), timing: .gif).outputSize == size(213, 120))
    }

    @Test("a scale given with a width or height is an error")
    func scaleWithSize() {
        #expect(errors(Project(width: 320, scale: 0.5)) == ["export.scale"])
        #expect(errors(Project(height: 180, scale: 0.5)) == ["export.scale"])
    }

    @Test("a width, height or scale of zero or less is an error")
    func notPositive() {
        #expect(errors(Project(width: 0)) == ["export.width"])
        #expect(errors(Project(height: -4)) == ["export.height"])
        #expect(errors(Project(scale: 0)) == ["export.scale"])
    }

    @Test("the output is never smaller than one pixel each way")
    func minimum() throws {
        #expect(try plan(Project(width: 1), source: video(width: 1000, height: 10), timing: .gif).outputSize == size(1, 1))
        #expect(try plan(Project(scale: 0.001), source: video(), timing: .gif).outputSize == size(1, 1))
    }
}
