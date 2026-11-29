// ABOUTME: Tests for the crop: cutting a rectangle out of a frame, reading it through a renderer, and planning with it.
// ABOUTME: Rule numbers refer to "Semantics" in docs/PROJECT_FORMAT.md.

import Foundation
import MutoCore
import Testing

/// Gives frames whose every pixel holds its own column and row, and records the sizes asked for.
private final class PositionRenderer: FrameRenderer, @unchecked Sendable {
    let info: SourceInfo
    private(set) var sizes: [PixelSize] = []

    init(size: PixelSize) {
        info = SourceInfo(duration: Time(seconds: 10), pixelSize: size, nominalFrameRate: 25)
    }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        sizes.append(size)
        return positions(size)
    }

    func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        frame
    }

    func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        frame
    }
}

private func positions(_ size: PixelSize) -> PixelBuffer {
    var bytes: [UInt8] = []
    for row in 0..<size.height {
        for column in 0..<size.width {
            bytes += [UInt8(column), UInt8(row), 0, 255]
        }
    }
    return PixelBuffer(size: size, bytes: bytes)!
}

private let video = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25)

@Suite("Crop")
struct CropTests {
    @Test("a rectangle of a frame is cut out row by row")
    func cut() {
        let part = positions(PixelSize(width: 8, height: 4)).cropped(to: PixelRect(x: 2, y: 1, width: 3, height: 2))
        #expect(part?.size == PixelSize(width: 3, height: 2))
        #expect(part?.bytes == [2, 1, 0, 255, 3, 1, 0, 255, 4, 1, 0, 255, 2, 2, 0, 255, 3, 2, 0, 255, 4, 2, 0, 255])
    }

    @Test("a rectangle that is empty or reaches outside the frame cuts nothing")
    func outside() {
        let frame = positions(PixelSize(width: 8, height: 4))
        #expect(frame.cropped(to: PixelRect(x: 6, y: 0, width: 3, height: 2)) == nil)
        #expect(frame.cropped(to: PixelRect(x: -1, y: 0, width: 3, height: 2)) == nil)
        #expect(frame.cropped(to: PixelRect(x: 0, y: 0, width: 0, height: 2)) == nil)
    }

    @Test("a crop is read from the whole frame at the size that brings the crop to the size asked for")
    func read() {
        let frame = PixelSize(width: 1920, height: 1080)
        let crop = PixelRect(x: 480, y: 270, width: 960, height: 540)
        #expect(cropRead(of: crop, in: frame, at: PixelSize(width: 960, height: 540))
            == CropRead(frameSize: frame, region: crop))
        #expect(cropRead(of: crop, in: frame, at: PixelSize(width: 480, height: 270))
            == CropRead(frameSize: PixelSize(width: 960, height: 540), region: PixelRect(x: 240, y: 135, width: 480, height: 270)))
    }

    @Test("the part read is whole pixels, and stays inside the frame when rounding would push it out")
    func readRounded() {
        let crop = PixelRect(x: 667, y: 100, width: 333, height: 250)
        let read = cropRead(of: crop, in: PixelSize(width: 1000, height: 500), at: PixelSize(width: 100, height: 75))
        #expect(read == CropRead(frameSize: PixelSize(width: 300, height: 150), region: PixelRect(x: 200, y: 30, width: 100, height: 75)))
    }

    @Test("a cropped renderer gives the crop's pixels, alone and through a sequential reader")
    func renderer() async throws {
        let whole = PositionRenderer(size: PixelSize(width: 8, height: 4))
        let cropped = whole.cropped(to: PixelRect(x: 2, y: 1, width: 4, height: 2))
        #expect(cropped.info.pixelSize == PixelSize(width: 4, height: 2))

        let frame = try await cropped.frame(at: .zero, size: PixelSize(width: 4, height: 2))
        #expect(frame.size == PixelSize(width: 4, height: 2))
        #expect(Array(frame.bytes.prefix(2)) == [2, 1])

        let small = try await cropped.makeSequentialReader().frame(at: .zero, size: PixelSize(width: 2, height: 1))
        #expect(small.size == PixelSize(width: 2, height: 1))
        #expect(Array(small.bytes.prefix(2)) == [1, 1])
        #expect(whole.sizes == [PixelSize(width: 8, height: 4), PixelSize(width: 4, height: 2)])
    }

    @Test("no crop, or a crop of the whole frame, reads frames as they are")
    func uncropped() async throws {
        let whole = PositionRenderer(size: PixelSize(width: 8, height: 4))
        _ = try await whole.cropped(to: nil).frame(at: .zero, size: PixelSize(width: 4, height: 2))
        _ = try await whole.cropped(to: PixelRect(x: 0, y: 0, width: 8, height: 4)).frame(at: .zero, size: PixelSize(width: 4, height: 2))
        #expect(whole.sizes == [PixelSize(width: 4, height: 2), PixelSize(width: 4, height: 2)])
    }

    @Test("the output is the size of the crop, and a width alone follows the crop's shape (rule 14)")
    func outputSize() throws {
        let crop = PixelRect(x: 100, y: 50, width: 200, height: 200)
        let cropped = try plan(Project(crop: crop), source: video, timing: .gif)
        #expect(cropped.outputSize == PixelSize(width: 200, height: 200))
        #expect(cropped.crop == crop)
        #expect(try plan(Project(crop: crop, width: 100), source: video, timing: .gif).outputSize == PixelSize(width: 100, height: 100))
        #expect(try plan(Project(crop: crop, scale: 0.5), source: video, timing: .gif).outputSize == PixelSize(width: 100, height: 100))
        #expect(try plan(Project(), source: video, timing: .gif).crop == nil)
    }

    @Test("a width and height must have the crop's shape")
    func shape() {
        let project = Project(crop: PixelRect(x: 0, y: 0, width: 200, height: 200), width: 320, height: 180)
        #expect(validate(project, source: video, timing: .gif).map(\.keyPath) == ["export.height"])
    }

    @Test("a crop must lie inside the source frame (rule 13)", arguments: [
        PixelRect(x: 500, y: 0, width: 200, height: 100), PixelRect(x: 0, y: 300, width: 100, height: 100),
        PixelRect(x: -1, y: 0, width: 100, height: 100)
    ])
    func outsideTheFrame(crop: PixelRect) {
        let problems = validate(Project(crop: crop), source: video, timing: .gif)
        #expect(problems == [Problem(severity: .error, keyPath: "frame.crop", message: "must lie inside the frame, 640 by 360")])
    }

    @Test("a crop must have a size (rule 13)")
    func empty() {
        let problems = validate(Project(crop: PixelRect(x: 10, y: 10, width: 0, height: 100)), source: video, timing: .gif)
        #expect(problems == [Problem(severity: .error, keyPath: "frame.crop", message: "must have a width and height greater than zero")])
    }

    @Test("export reads the whole frame in order and encodes the crop")
    func exported() async throws {
        let renderer = RecordingRenderer(info: SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 4, height: 4), nominalFrameRate: 25))
        let encoder = RecordingEncoder()
        let plan = RenderPlan(outputSize: PixelSize(width: 1, height: 1), crop: PixelRect(x: 2, y: 2, width: 2, height: 2), loopsForever: true, frames: [
            PlannedFrame(sourceTime: Time(seconds: 1), delay: Time(seconds: 0.04)),
            PlannedFrame(sourceTime: Time(seconds: 2), delay: Time(seconds: 0.04))
        ])
        try await export(plan, quality: 90, renderer: renderer, encoder: encoder, to: URL(fileURLWithPath: "/tmp/out.gif"))
        #expect(renderer.readerRequests.count == 1)
        #expect(renderer.readerRequests.first?.map(\.size) == [PixelSize(width: 2, height: 2), PixelSize(width: 2, height: 2)])
        #expect(encoder.settings.first?.size == PixelSize(width: 1, height: 1))
        #expect(encoder.appended.count == 2)
    }

    @Test("the size estimate reads the whole frame and measures the crop")
    func estimated() async throws {
        let renderer = RecordingRenderer(info: SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 4, height: 4), nominalFrameRate: 25))
        let encoder = RecordingEncoder()
        let plan = RenderPlan(outputSize: PixelSize(width: 2, height: 2), crop: PixelRect(x: 2, y: 2, width: 2, height: 2), loopsForever: true, frames: [
            PlannedFrame(sourceTime: Time(seconds: 1), delay: Time(seconds: 0.04))
        ])
        _ = try? await estimateSize(of: plan, quality: 90, renderer: renderer, encoder: encoder, scratch: FileManager.default.temporaryDirectory)
        #expect(renderer.readerRequests.first?.map(\.size) == [PixelSize(width: 4, height: 4)])
        #expect(encoder.settings.first?.size == PixelSize(width: 2, height: 2))
    }
}

@Suite("Editor: crop")
@MainActor
struct EditorCropTests {
    private func makeEditor() -> Editor {
        Editor(source: video)
    }

    private let crop = PixelRect(x: 100, y: 50, width: 320, height: 180)

    @Test("setting a crop makes it the frame the output is made from, as one undo step")
    func set() {
        let editor = makeEditor()
        #expect(editor.frameSize == PixelSize(width: 640, height: 360))
        editor.setCrop(crop)
        #expect(editor.project == Project(crop: crop))
        #expect(editor.frameSize == PixelSize(width: 320, height: 180))
        #expect(editor.outputSize == PixelSize(width: 320, height: 180))
        editor.undo()
        #expect(editor.project == Project())
    }

    @Test("a crop is moved and shrunk to lie inside the source frame")
    func clamped() {
        let editor = makeEditor()
        editor.setCrop(PixelRect(x: 600, y: -20, width: 200, height: 500))
        #expect(editor.project.crop == PixelRect(x: 440, y: 0, width: 200, height: 360))
        editor.setCrop(PixelRect(x: 10, y: 10, width: 0, height: 0))
        #expect(editor.project.crop == PixelRect(x: 10, y: 10, width: 1, height: 1))
    }

    @Test("no crop, or a crop of the whole frame, removes the crop")
    func removed() {
        let editor = makeEditor()
        editor.setCrop(crop)
        editor.setCrop(PixelRect(x: 0, y: 0, width: 640, height: 360))
        #expect(editor.project == Project())
        editor.setCrop(crop)
        editor.setCrop(nil)
        #expect(editor.project == Project())
    }

    @Test("the output keeps its pixels for each pixel of the source when the crop changes")
    func keepsScale() {
        let editor = makeEditor()
        editor.setOutputWidth(320)
        editor.setCrop(crop)
        #expect(editor.project == Project(crop: crop, scale: 0.5))
        #expect(editor.outputSize == PixelSize(width: 160, height: 90))
        editor.setCrop(nil)
        #expect(editor.project == Project(scale: 0.5))
    }

    @Test("a size is kept to no more than the size of the crop")
    func sizeWithinCrop() {
        let editor = makeEditor()
        editor.setCrop(crop)
        editor.setOutputWidth(500)
        #expect(editor.project == Project(crop: crop))
        editor.setOutputHeight(90)
        #expect(editor.outputSize == PixelSize(width: 160, height: 90))
    }

    @Test("crop is named in text as an action: four whole numbers, or none to remove it")
    func action() {
        #expect(EditorAction(name: "crop", values: [100, 50, 320, 180]) == .setCrop(crop))
        #expect(EditorAction(name: "crop", values: []) == .setCrop(nil))
        #expect(EditorAction(name: "crop", values: [100, 50, 320]) == nil)
        #expect(EditorAction(name: "crop", values: [100, 50, 320.5, 180]) == nil)
        let editor = makeEditor()
        editor.perform(.setCrop(crop))
        #expect(editor.project == Project(crop: crop))
    }
}
