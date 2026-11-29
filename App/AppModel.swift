// ABOUTME: The window's state: the open source, its editor, the preview frame, playback and export.
// ABOUTME: It holds no edit logic; every edit is an EditorAction performed by the editor.

import AppKit
import MutoAdapters
import MutoCore
import MutoGIF
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppModel {
    struct OpenSource {
        let url: URL
        let renderer: any FrameRenderer
        let editor: Editor
        let thumbnails: ThumbnailStore
        /// The source's sound, when it has any.
        let sound: (any SoundPlayer)?
    }

    private(set) var source: OpenSource?
    private(set) var previewImage: CGImage?
    private(set) var isPlaying = false
    /// 0 to 1 while an export encodes.
    private var encodingExportProgress: Double?
    /// Whether an export waits for the encoded output that is already being made.
    private var exportAwaitsEncoding = false
    /// 0 to 1 while an export runs.
    var exportProgress: Double? { exportAwaitsEncoding ? outputMeasure.encodingProgress ?? 0 : encodingExportProgress }
    var errorMessage: String?
    /// Counts the outputs put on the clipboard.
    var copiedOutputs = 0
    /// The project file the edit was opened from or last saved to.
    var projectFile: URL?
    /// A subtitle file found beside the source just opened, until the offer to import it is answered.
    var subtitleOffer: URL?
    /// Whether the source's sound is heard during playback, and how loud from 0 to 1. Kept between launches.
    var soundIsOn = SoundSettings.isOn {
        didSet { soundSettingsChanged() }
    }
    var soundVolume = SoundSettings.volume {
        didSet { soundSettingsChanged() }
    }
    var tool: EditTool = .select {
        didSet { if tool != oldValue { toolChanged(from: oldValue) } }
    }
    /// The rectangle being drawn with the crop tool, in source pixels. Nil when another tool is in use.
    var cropDraft: PixelRect?
    var cropAspect = CropAspect.free
    /// Set when a caption's text is to be typed, so that its text field takes the keyboard.
    var captionTextFocus: CaptionTextFocus?
    /// The preview's height before rows were added to or taken from the window, until the window has made up for them.
    var previewHeightToKeep: Double?
    /// Which rows were under the preview when last looked at: the caption row, the caption track and the zoom track.
    var rowsUnderPreview: [Bool] = []

    /// Bumped on every editor change, so views that read editor state are redrawn.
    private var revision = 0
    private var playback: PlaybackRun?
    /// The project whose plan is being played.
    private var playingProject: Project?
    /// What the last run of playback did, or the one in progress.
    var playbackStatistics: PlaybackStatistics { playback?.statistics ?? lastPlaybackStatistics }
    private var lastPlaybackStatistics = PlaybackStatistics()
    private var isRenderingPreview = false
    private var previewIsStale = false

    /// The preview's area in the window, in points, and the screen pixels per point. Set by the view.
    var previewArea = PointSize(width: 0, height: 0) {
        didSet {
            guard previewArea != oldValue else { return }
            keepPreviewHeight()
            refreshPreview()
        }
    }
    var displayScale = 2.0
    /// The output size the window was last fitted to.
    private var fittedSize: PixelSize?

    /// The size of the export, and the encoded output when there is one.
    let outputMeasure = OutputMeasure()
    /// Whether the preview is to show the encoded output, which it does once that has been made.
    var wantsGIFPreview = false {
        didSet { if wantsGIFPreview != oldValue { updateGIFOutput() } }
    }
    /// The encoded output as the preview shows it, while it is wanted and has been made.
    var gifOutput: GIFOutput?

    /// The size of the frame the output is made from: the crop, or the whole source frame.
    var frameSize: PixelSize? { editor?.frameSize }

    /// What the preview shows: the output, or the whole source frame while the crop tool is in use.
    var previewedSize: PixelSize? { tool == .crop ? source?.renderer.info.pixelSize : outputSize }
    var previewedCrop: PixelRect? { tool == .crop ? nil : source?.editor.project.crop }
    /// Captions belong to the output, so they are left off the whole frame the crop tool shows.
    var previewedCaptions: [PlannedCaption] { tool == .crop ? [] : (source?.editor.project).map { plannedCaptions(of: $0) } ?? [] }

    /// Whether a frame smaller than the preview's area is enlarged to fill it. Otherwise it is shown at full size, in the middle.
    var previewEnlarges = false {
        didSet { if previewEnlarges != oldValue { refreshPreview() } }
    }

    /// Screen pixels per pixel of what the preview shows; 1 is full size.
    var previewScale: Double {
        let fitting = previewedSize.map { PreviewFit.scale(of: $0, shownIn: previewArea, displayScale: displayScale) } ?? 0
        return previewEnlarges ? fitting : min(fitting, 1)
    }

    /// Where a frame of `size` is shown inside the preview's `area`, in points.
    func previewRect(of size: PixelSize, in area: CGSize) -> CGRect {
        fittedRect(of: size, in: area, largestScale: previewEnlarges ? nil : 1 / displayScale)
    }

    var hasSource: Bool { source != nil }

    /// Whether the settings panel is open. Kept between launches.
    var showsSettings = UserDefaults.standard.bool(forKey: "showsSettings") {
        didSet { UserDefaults.standard.set(showsSettings, forKey: "showsSettings") }
    }
    /// The parts of the window whose text fields have the keyboard, so single-key shortcuts must not take what is typed.
    var typingIn: Set<TypingPlace> = []

    private var editor: Editor? {
        _ = revision
        return source?.editor
    }

    var playhead: Time { editor?.playhead ?? .zero }
    var segments: [TimeRange] { editor?.segments ?? [] }
    var selectedSegment: Int? { editor?.selectedSegment }
    var selectedCut: Int? { editor?.selectedCut }
    var selectedCaption: Int? { editor?.selectedCaption }
    var selectedCaptions: Set<Int> { editor?.selectedCaptions ?? [] }
    var selectedZoom: Int? { editor?.selectedZoom }
    var cuts: [TimeRange] { editor?.cuts ?? [] }
    var duration: Time { editor?.source.duration ?? .zero }
    var canUndo: Bool { editor?.canUndo ?? false }
    var canRedo: Bool { editor?.canRedo ?? false }
    var project: Project? { editor?.project }
    var outputSize: PixelSize? { editor?.outputSize }
    /// How long the output plays for, one time through.
    var outputDuration: Time? { (try? plan())?.duration }

    /// How the frame rate picker names the default for the source.
    var defaultFrameRateLabel: String {
        guard let info = source?.renderer.info, info.frameDurations == nil else { return "Source frames" }
        let rate = defaultFrameRate(forNominalRate: info.nominalFrameRate)
        return "Automatic (\(rate.formatted(.number.precision(.fractionLength(0...2)))) fps)"
    }

    func plan() throws -> RenderPlan? {
        try editor?.plan(timing: .gif)
    }

    // MARK: Editing

    func perform(_ action: EditorAction) {
        source?.editor.perform(action)
    }

    /// Playback stops for a drag, so the preview shows the edge being moved.
    func beginGesture() {
        setPlaying(false)
        source?.editor.beginGesture()
    }

    func endGesture() {
        source?.editor.endGesture()
    }

    private func editorChanged() {
        revision += 1
        noteRowsUnderPreview()
        // Playback follows one plan; an edit made while playing needs a plan of its own.
        if isPlaying, let project = source?.editor.project, project != playingProject {
            setPlaying(true)
        }
        // The window follows the output's size when that changes, and is the user's to resize in between.
        if let outputSize, outputSize != fittedSize {
            fittedSize = outputSize
            fitWindow(to: outputSize)
        }
        if let source, source.editor.project != outputMeasure.project {
            outputMeasure.measure(source.editor.project, plan: try? source.editor.plan(timing: .gif), renderer: source.renderer)
        }
        updateGIFOutput()
        refreshPreview()
    }

    // MARK: Preview

    /// The size frames are rendered at for the preview: as many pixels as it shows, and never more than the output has.
    private var previewPixelSize: PixelSize? {
        guard let full = previewedSize else { return nil }
        return full.scaled(toFit: Int((Double(max(full.width, full.height)) * previewScale).rounded(.up)))
    }

    /// Renders the frame at the playhead. While one render runs, later requests collapse into one more.
    /// Playback puts its own frames on show, so nothing is rendered here while it runs.
    func refreshPreview() {
        guard !isPlaying else { return }
        guard !isRenderingPreview else {
            previewIsStale = true
            return
        }
        guard let source, let size = previewPixelSize else { return }
        isRenderingPreview = true
        let time = source.editor.playhead
        let renderer = previewRenderer(of: source)
        let gif = shownGIFOutput
        Task {
            let frame = if let gif {
                try? await gif.renderer.frame(at: gif.outputTime(forSourceTime: time), size: size)
            } else {
                try? await renderer.frame(at: time, size: size)
            }
            let image = try? frame?.makeCGImage()
            // Playback that began while this frame was rendered has shown later ones.
            if let image, self.source?.url == source.url, !isPlaying {
                previewImage = image
            }
            isRenderingPreview = false
            if previewIsStale {
                previewIsStale = false
                refreshPreview()
            }
        }
    }

    // MARK: Playback

    func setPlaying(_ playing: Bool) {
        let wasPlaying = isPlaying
        if let playback {
            lastPlaybackStatistics = playback.statistics
            playback.stop()
        }
        playback = nil
        isPlaying = false
        source?.sound?.stop()
        // The source preview is timed without the format's rounding of delays, which a screen shows as judder. The encoded output has them.
        let gif = shownGIFOutput
        guard playing, let source, let plan = gif?.plan ?? (try? source.editor.plan(timing: TimingModel.gif.playback)), !plan.frames.isEmpty,
              let view = NSApp.windows.first(where: { $0.isVisible && !($0 is NSPanel) })?.contentView else {
            // Playback may have skipped the frame at the playhead.
            if wasPlaying { refreshPreview() }
            return
        }
        let editor = source.editor
        isPlaying = true
        playingProject = editor.project
        var index = plan.frameIndex(forSourceTime: editor.playbackStart)
        if index == plan.frames.count - 1 { index = 0 }
        let reader = gif?.renderer.makeSequentialReader()
            ?? previewRenderer(of: source).makeSequentialReader()
        let run = PlaybackRun(plan: plan, from: index, reader: reader, readsOutputTime: gif != nil)
        // Where playback last put the playhead. A playhead somewhere else was moved by the user.
        var placed = editor.playhead
        run.size = { [weak self] in self?.previewPixelSize }
        run.show = { [weak self] frame, image, previous in
            guard let self else { return }
            previewImage = image
            editor.setPlayhead(frame.sourceTime)
            placed = editor.playhead
            cueSound(after: previous, at: frame.sourceTime)
        }
        run.movedTo = {
            guard editor.playhead != placed else { return nil }
            placed = editor.playhead
            return plan.frameIndex(forSourceTime: editor.playbackStart)
        }
        run.ended = { [weak self] in self?.setPlaying(false) }
        playback = run
        run.start(in: view)
    }

    // MARK: Export

    func chooseExportDestination() {
        guard let source else { return }
        let suggestion = defaultOutputURL(forSource: source.url, fileExtension: "gif")
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.gif]
        panel.directoryURL = suggestion.deletingLastPathComponent()
        panel.nameFieldStringValue = suggestion.lastPathComponent
        // The output is encoded while the name is chosen.
        outputMeasure.requireEncoded()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                try await export(to: url)
            } catch {
                errorMessage = "Export failed: \(Self.words(for: error))"
            }
        }
    }

    /// Writes the current edit to `url`, replacing any file there. The caller has confirmed the destination.
    func export(to url: URL) async throws {
        try await outputData()?.write(to: url, options: .atomic)
    }

    /// The encoded output of the current edit: the one already made or being made, or failing that one encoded here.
    func outputData() async throws -> Data? {
        // The edit as it is now is the one exported, whatever is changed while it encodes.
        guard let source, let plan = try plan() else { return nil }
        let quality = source.editor.project.quality
        exportAwaitsEncoding = true
        let encoded = await outputMeasure.encodedOutputWhenReady(of: source.editor.project)
        exportAwaitsEncoding = false
        if let encoded { return encoded }
        setPlaying(false)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-export-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }
        encodingExportProgress = 0
        defer { encodingExportProgress = nil }
        let renderer = source.renderer
        try await Task.detached {
            try await MutoCore.export(plan, quality: quality, renderer: renderer, encoder: WholeFileEncoder(MutoGIFEncoder()), to: url) { done, total in
                // A report can arrive after the export has ended; it must not bring the progress bar back.
                Task { @MainActor in
                    if self.encodingExportProgress != nil { self.encodingExportProgress = Double(done) / Double(total) }
                }
            }
        }.value
        return try Data(contentsOf: url)
    }

    func export(toPath path: String, overwrite: Bool) async throws {
        if FileManager.default.fileExists(atPath: path), !overwrite {
            throw ExportDestinationExists(path: path)
        }
        try await export(to: URL(fileURLWithPath: path))
    }
}

extension AppModel {
    // MARK: Opening

    /// Opens a source, or a project file with the source it names.
    func open(_ url: URL) async throws {
        if url.pathExtension.lowercased() == projectFileExtension {
            try await openProject(at: url)
        } else {
            try await open(url, editing: Project())
            projectFile = nil
        }
    }

    /// Opens the source at `url` with `project` as its edit, once `accept` has passed the project for that source.
    func open(_ url: URL, editing project: Project, accept: (SourceInfo) throws -> Void = { _ in }) async throws {
        let renderer = try await openSource(at: url)
        try accept(renderer.info)
        setPlaying(false)
        tool = .select
        let editor = Editor(source: renderer.info, project: project)
        editor.onChange = { [weak self] in self?.editorChanged() }
        let sound = await openSound(at: url)
        sound?.volume = soundVolume
        source = OpenSource(url: url, renderer: renderer, editor: editor, thumbnails: ThumbnailStore(renderer: renderer), sound: sound)
        errorMessage = nil
        previewImage = nil
        fittedSize = nil
        outputMeasure.reset()
        outputMeasure.onEncoded = { [weak self] in self?.updateGIFOutput() }
        wantsGIFPreview = false
        editorChanged()
        subtitleOffer = Self.subtitles(beside: url)
    }

    func openReportingErrors(_ url: URL) {
        Task {
            do {
                try await open(url)
            } catch {
                errorMessage = Self.words(for: error)
            }
        }
    }

    /// What went wrong, in words to show. Muto's own errors describe themselves in a sentence; an error of the system's is a class,
    /// which prints as its domain and codes, so its failure reason is shown.
    static func words(for error: any Error) -> String {
        guard type(of: error) is AnyClass else { return "\(error)" }
        return (error as NSError).localizedFailureReason ?? error.localizedDescription
    }

    func chooseSource() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .gif] + Self.projectFileTypes
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            openReportingErrors(url)
        }
    }
}
