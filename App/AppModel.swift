// ABOUTME: The window's state: the open source, its editor, the preview frame, playback and export.
// ABOUTME: It holds no edit logic; every edit is an EditorAction performed by the editor.

import AppKit
import MutoAdapters
import MutoCore
import MutoGIF
import Observation
import UniformTypeIdentifiers

struct ExportDestinationExists: Error, CustomStringConvertible {
    var path: String
    var description: String { "\(path) exists" }
}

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
    /// 0 to 1 while an export runs.
    private(set) var exportProgress: Double?
    var errorMessage: String?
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
    /// Which rows were under the preview when last looked at: the caption row and the caption track.
    var rowsUnderPreview: [Bool] = [false, false]

    /// Bumped on every editor change, so views that read editor state are redrawn.
    private var revision = 0
    private var playback: Task<Void, Never>?
    /// The project whose plan is being played.
    private var playingProject: Project?
    /// Reads the frames of the playback in progress, in order.
    private var playbackReader: (any SequentialFrameReader)?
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

    /// The size of a source frame in pixels.
    /// The size of the frame the output is made from: the crop, or the whole source frame.
    var frameSize: PixelSize? { editor?.frameSize }

    /// What the preview shows: the output, or the whole source frame while the crop tool is in use.
    var previewedSize: PixelSize? { tool == .crop ? source?.renderer.info.pixelSize : outputSize }
    private var previewedCrop: PixelRect? { tool == .crop ? nil : source?.editor.project.crop }
    /// Captions belong to the output, so they are left off the whole frame the crop tool shows.
    private var previewedCaptions: [PlannedCaption] { tool == .crop ? [] : (source?.editor.project).map { plannedCaptions(of: $0) } ?? [] }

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
    /// Whether a text field has the keyboard, so single-key shortcuts must not take what is typed.
    var isTyping = false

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
        refreshPreview()
    }

    // MARK: Preview

    /// Renders the frame at the playhead. While one render runs, later requests collapse into one more.
    func refreshPreview() {
        guard !isRenderingPreview else {
            previewIsStale = true
            return
        }
        guard let source, let full = previewedSize else { return }
        isRenderingPreview = true
        let time = source.editor.playhead
        // As many pixels as the preview shows, and never more than the output has.
        let shown = Int((Double(max(full.width, full.height)) * previewScale).rounded(.up))
        let size = full.scaled(toFit: shown)
        let reader = playbackReader
        let crop = previewedCrop
        let captions = previewedCaptions
        Task {
            // Playback reads its frames in order; anything else asks the renderer for the one frame.
            let frame = if let reader {
                try? await reader.frame(at: time, size: size)
            } else {
                try? await source.renderer.cropped(to: crop).captioned(captions).frame(at: time, size: size)
            }
            let image = try? frame?.makeCGImage()
            if let image, self.source?.url == source.url {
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
        playback?.cancel()
        playback = nil
        playbackReader = nil
        isPlaying = false
        source?.sound?.stop()
        guard playing, let editor = source?.editor, let plan = try? editor.plan(timing: .gif) else {
            // Playback may have skipped the frame at the playhead.
            if wasPlaying { refreshPreview() }
            return
        }
        isPlaying = true
        playingProject = editor.project
        playbackReader = source?.renderer.cropped(to: previewedCrop).captioned(previewedCaptions).makeSequentialReader()
        var index = plan.frameIndex(forSourceTime: editor.playbackStart)
        if index == plan.frames.count - 1 { index = 0 }
        playback = Task {
            let clock = ContinuousClock()
            // When the frame on show is due to be replaced. Kept as a running total so playback keeps time.
            var due = clock.now
            // The source time of the frame shown before this one, for the sound to follow. Nil where playback starts afresh.
            var previous: Time?
            while !Task.isCancelled {
                let frame = plan.frames[index]
                editor.setPlayhead(frame.sourceTime)
                cueSound(after: previous, at: frame.sourceTime)
                previous = frame.sourceTime
                let shown = editor.playhead
                due += .seconds(frame.delay.seconds)
                try? await clock.sleep(until: due)
                // A playhead that is no longer where playback put it was moved by the user; carry on from there.
                if editor.playhead != shown {
                    index = plan.frameIndex(forSourceTime: editor.playbackStart)
                    due = clock.now
                    previous = nil
                    continue
                }
                index += 1
                // Frames whose time has already passed are skipped.
                while index < plan.frames.count - 1, due + .seconds(plan.frames[index].delay.seconds) < clock.now {
                    due += .seconds(plan.frames[index].delay.seconds)
                    index += 1
                }
                if index == plan.frames.count {
                    guard plan.loopsForever else { break }
                    index = 0
                    previous = nil
                }
            }
            if !Task.isCancelled { setPlaying(false) }
        }
    }

    // MARK: Export

    func chooseExportDestination() {
        guard let source else { return }
        let suggestion = defaultOutputURL(forSource: source.url, fileExtension: "gif")
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.gif]
        panel.directoryURL = suggestion.deletingLastPathComponent()
        panel.nameFieldStringValue = suggestion.lastPathComponent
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
        guard let source, let plan = try plan() else { return }
        if let encoded = outputMeasure.encodedOutput(of: source.editor.project) {
            try encoded.write(to: url)
            return
        }
        setPlaying(false)
        exportProgress = 0
        defer { exportProgress = nil }
        let quality = source.editor.project.quality
        let renderer = source.renderer
        try await Task.detached {
            try await MutoCore.export(plan, quality: quality, renderer: renderer, encoder: WholeFileEncoder(MutoGIFEncoder()), to: url) { done, total in
                // A report can arrive after the export has ended; it must not bring the progress bar back.
                Task { @MainActor in
                    if self.exportProgress != nil { self.exportProgress = Double(done) / Double(total) }
                }
            }
        }.value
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

    func open(_ url: URL) async throws {
        setPlaying(false)
        tool = .select
        let renderer = try await openSource(at: url)
        let editor = Editor(source: renderer.info)
        editor.onChange = { [weak self] in self?.editorChanged() }
        let sound = await openSound(at: url)
        sound?.volume = soundVolume
        source = OpenSource(url: url, renderer: renderer, editor: editor, thumbnails: ThumbnailStore(renderer: renderer), sound: sound)
        errorMessage = nil
        previewImage = nil
        fittedSize = nil
        outputMeasure.reset()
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
        panel.allowedContentTypes = [.movie, .gif]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            openReportingErrors(url)
        }
    }
}
