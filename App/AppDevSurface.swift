// ABOUTME: The app's implementation of the dev server's surface port, over the window's model.
// ABOUTME: Compiled only in debug builds.

#if DEBUG
import AppKit
import MutoCore
import MutoDevHTTP

@MainActor
final class AppDevSurface: DevHTTPSurface {
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    func state() -> DevState {
        DevState(
            sourcePath: model.source?.url.path,
            source: model.source?.renderer.info,
            playheadSeconds: model.playhead.seconds,
            segments: model.segments.map { [$0.start.seconds, $0.end.seconds] },
            selectedSegment: model.selectedSegment,
            canUndo: model.canUndo,
            canRedo: model.canRedo,
            isPlaying: model.isPlaying,
            isExporting: model.exportProgress != nil,
            lastError: model.errorMessage
        )
    }

    func project() -> Project? {
        model.project
    }

    func plan() throws -> RenderPlan? {
        try model.plan()
    }

    func open(path: String) async throws {
        try await model.open(URL(fileURLWithPath: path))
    }

    func perform(_ action: EditorAction) -> Bool {
        guard model.hasSource else { return false }
        model.perform(action)
        return true
    }

    func setPlaying(_ playing: Bool) {
        model.setPlaying(playing)
    }

    func export(toPath path: String, overwrite: Bool) async throws {
        try await model.export(toPath: path, overwrite: overwrite)
    }

    func screenshotPNG() -> Data? {
        guard let view = NSApp.windows.first(where: \.isVisible)?.contentView,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])
    }
}
#endif
