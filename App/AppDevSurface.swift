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
        var state = DevState(
            sourcePath: model.source?.url.path,
            source: model.source?.renderer.info,
            playheadSeconds: model.playhead.seconds,
            segments: model.segments.map { [$0.start.seconds, $0.end.seconds] },
            selectedSegment: model.selectedSegment,
            selectedCut: model.selectedCut,
            tool: String(describing: model.tool),
            canUndo: model.canUndo,
            canRedo: model.canRedo,
            isPlaying: model.isPlaying,
            isExporting: model.exportProgress != nil,
            isTyping: model.isTyping,
            showsSettings: model.showsSettings,
            lastError: model.errorMessage
        )
        state.cropDraft = model.cropDraft
        state.playbackRate = model.playbackRate
        state.selectedCaption = model.selectedCaption
        state.selectedZoom = model.selectedZoom
        state.selectedCaptions = model.selectedCaptions.sorted()
        state.subtitleOffer = model.subtitleOffer?.path
        state.hasSound = model.hasSound
        state.soundIsOn = model.soundIsOn
        state.soundVolume = model.soundVolume
        state.heardSoundSeconds = model.heardSound?.seconds
        let playback = model.playbackStatistics
        state.playbackRefreshRate = playback.refreshRate
        state.playbackFramesHeldForRefreshes = Dictionary(uniqueKeysWithValues: playback.framesHeldForRefreshes.map { (String($0.key), $0.value) })
        state.playbackLateFrames = playback.lateFrames
        state.sizeBytes = model.outputMeasure.bytes
        state.sizeIsExact = model.outputMeasure.isExact
        state.sizeIsCurrent = model.outputMeasure.isCurrent
        state.wantsGIFPreview = model.wantsGIFPreview
        state.windowTitle = model.windowTitle
        state.hasUnsavedEdits = model.hasUnsavedEdits
        state.copiedOutputs = model.copiedOutputs
        state.notice = model.notice?.text
        state.noticeKind = model.notice.map { String(describing: $0.kind) }
        state.showsGIFPreview = model.showsGIFPreview
        state.encodingProgress = model.outputMeasure.encodingProgress
        return state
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

    func setTool(_ name: String) -> Bool {
        let tools: [EditTool] = [.select, .blade, .crop, .text, .zoom]
        guard model.hasSource, let tool = tools.first(where: { String(describing: $0) == name }) else { return false }
        model.tool = tool
        return true
    }

    func saveProject(toPath path: String, overwrite: Bool) throws {
        try model.saveProject(toPath: path, overwrite: overwrite)
    }

    func send(_ input: DevInput) async -> Bool {
        guard let window, window.isKeyWindow, NSApp.isActive else { return false }
        await DevInputSender(window: window).send(input)
        return true
    }

    private var window: NSWindow? {
        AppModel.editWindow
    }

    func screenshotPNG() -> Data? {
        guard let view = window?.contentView,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])
    }
}
#endif
