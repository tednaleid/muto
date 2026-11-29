// ABOUTME: A recording fake of DevHTTPSurface.
// ABOUTME: It returns canned values and records every call so route tests can assert on them.

import Foundation
import MutoCore
import MutoDevHTTP

struct FakeFailure: Error, CustomStringConvertible {
    var description: String
}

@MainActor
final class FakeSurface: DevHTTPSurface {
    var hasSource = true
    var isInFront = true
    var screenshot: Data?
    var failure: FakeFailure?

    private(set) var opened: [String] = []
    private(set) var performed: [EditorAction] = []
    private(set) var playing: [Bool] = []
    private(set) var exported: [String] = []
    private(set) var savedProjects: [String] = []
    private(set) var tools: [String] = []
    private(set) var sent: [DevInput] = []

    func state() -> DevState {
        DevState(sourcePath: hasSource ? "/clips/demo.mp4" : nil, playheadSeconds: 1.5, segments: [[1, 4]], canUndo: true)
    }

    func project() -> Project? {
        hasSource ? Project(fps: 20) : nil
    }

    func plan() throws -> RenderPlan? {
        guard hasSource else { return nil }
        return RenderPlan(outputSize: PixelSize(width: 4, height: 2), loopsForever: true, frames: [
            PlannedFrame(sourceTime: Time(seconds: 1), delay: Time(seconds: 0.05)),
            PlannedFrame(sourceTime: Time(seconds: 1.05), delay: Time(seconds: 0.05))
        ])
    }

    func open(path: String) async throws {
        if let failure { throw failure }
        opened.append(path)
    }

    func perform(_ action: EditorAction) -> Bool {
        guard hasSource else { return false }
        performed.append(action)
        return true
    }

    func setPlaying(_ playing: Bool) {
        self.playing.append(playing)
    }

    func setTool(_ name: String) -> Bool {
        tools.append(name)
        return name != "hammer"
    }

    func saveProject(toPath path: String, overwrite: Bool) throws {
        if let failure { throw failure }
        savedProjects.append("\(path) overwrite=\(overwrite)")
    }

    func export(toPath path: String, overwrite: Bool) async throws {
        exported.append("\(path) overwrite=\(overwrite)")
    }

    func screenshotPNG() -> Data? {
        screenshot
    }

    func send(_ input: DevInput) async -> Bool {
        guard isInFront else { return false }
        sent.append(input)
        return true
    }
}
