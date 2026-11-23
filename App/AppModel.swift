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
    }

    private(set) var source: OpenSource?
    private(set) var previewImage: CGImage?
    private(set) var isPlaying = false
    /// 0 to 1 while an export runs.
    private(set) var exportProgress: Double?
    var errorMessage: String?
    var tool: TimelineTool = .select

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
        didSet { if previewArea != oldValue { refreshPreview() } }
    }
    var displayScale = 2.0
    /// The output size the window was last fitted to.
    private var fittedSize: PixelSize?

    /// The estimated size of the export in bytes. It stays on show while a newer one is worked out.
    private(set) var sizeEstimate: Int?
    /// Whether the estimate is for the project as it is now.
    private(set) var sizeEstimateIsCurrent = false
    private var estimatedProject: Project?
    private var estimation: Task<Void, Never>?
    /// How long the project must stay unchanged before its size is estimated.
    private static let estimateDelay = Duration.milliseconds(400)

    /// The size of a source frame in pixels.
    var sourceSize: PixelSize? { source?.renderer.info.pixelSize }

    /// Screen pixels per output pixel in the preview; 1 is full size.
    var previewScale: Double {
        outputSize.map { PreviewFit.scale(of: $0, shownIn: previewArea, displayScale: displayScale) } ?? 0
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
    var cuts: [TimeRange] { editor?.cuts ?? [] }
    var duration: Time { editor?.source.duration ?? .zero }
    var canUndo: Bool { editor?.canUndo ?? false }
    var canRedo: Bool { editor?.canRedo ?? false }
    var project: Project? { editor?.project }
    var outputSize: PixelSize? { editor?.outputSize }

    /// How the frame rate picker names the default for the source.
    var defaultFrameRateLabel: String {
        guard let info = source?.renderer.info, info.frameDurations == nil else { return "Source frames" }
        let rate = defaultFrameRate(forNominalRate: info.nominalFrameRate)
        return "Automatic (\(rate.formatted(.number.precision(.fractionLength(0...2)))) fps)"
    }

    func plan() throws -> RenderPlan? {
        try editor?.plan(timing: .gif)
    }

    // MARK: Opening

    func open(_ url: URL) async throws {
        setPlaying(false)
        let renderer = try await openSource(at: url)
        let editor = Editor(source: renderer.info)
        editor.onChange = { [weak self] in self?.editorChanged() }
        source = OpenSource(url: url, renderer: renderer, editor: editor, thumbnails: ThumbnailStore(renderer: renderer))
        errorMessage = nil
        previewImage = nil
        fittedSize = nil
        sizeEstimate = nil
        estimatedProject = nil
        editorChanged()
    }

    func openReportingErrors(_ url: URL) {
        Task {
            do {
                try await open(url)
            } catch {
                errorMessage = "Cannot open \(url.lastPathComponent): \(error)"
            }
        }
    }

    func chooseSource() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .gif]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            openReportingErrors(url)
        }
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
        // Playback follows one plan; an edit made while playing needs a plan of its own.
        if isPlaying, let project = source?.editor.project, project != playingProject {
            setPlaying(true)
        }
        // The window follows the output's size when that changes, and is the user's to resize in between.
        if let outputSize, outputSize != fittedSize {
            fittedSize = outputSize
            fitWindow(to: outputSize)
        }
        if let project = source?.editor.project, project != estimatedProject {
            estimateSizeSoon(of: project)
        }
        refreshPreview()
    }

    // MARK: Size estimate

    /// Estimates the export's size once the project has stopped changing for a moment.
    private func estimateSizeSoon(of project: Project) {
        estimatedProject = project
        sizeEstimateIsCurrent = false
        estimation?.cancel()
        guard let source, let plan = try? source.editor.plan(timing: .gif) else { return }
        let renderer = source.renderer
        estimation = Task.detached(priority: .utility) { [weak self] in
            try? await Task.sleep(for: Self.estimateDelay)
            guard !Task.isCancelled else { return }
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("muto-estimate-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: scratch) }
            let bytes = try? await estimateSize(
                of: plan, quality: project.quality, renderer: renderer, encoder: MutoGIFEncoder(), scratch: scratch
            )
            await self?.showEstimate(bytes, of: project)
        }
    }

    /// An estimate that finishes after the project has changed again is dropped.
    private func showEstimate(_ bytes: Int?, of project: Project) {
        guard project == estimatedProject, let bytes else { return }
        sizeEstimate = bytes
        sizeEstimateIsCurrent = true
    }

    // MARK: Preview

    /// Renders the frame at the playhead. While one render runs, later requests collapse into one more.
    private func refreshPreview() {
        guard !isRenderingPreview else {
            previewIsStale = true
            return
        }
        guard let source else { return }
        isRenderingPreview = true
        let time = source.editor.playhead
        // As many pixels as the preview shows, and never more than the output has.
        let full = source.editor.outputSize
        let shown = Int((Double(max(full.width, full.height)) * previewScale).rounded(.up))
        let size = full.scaled(toFit: shown)
        let reader = playbackReader
        Task {
            // Playback reads its frames in order; anything else asks the renderer for the one frame.
            let frame = if let reader {
                try? await reader.frame(at: time, size: size)
            } else {
                try? await source.renderer.frame(at: time, size: size)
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
        guard playing, let editor = source?.editor, let plan = try? editor.plan(timing: .gif) else {
            // Playback may have skipped the frame at the playhead.
            if wasPlaying { refreshPreview() }
            return
        }
        isPlaying = true
        playingProject = editor.project
        playbackReader = source?.renderer.makeSequentialReader()
        var index = plan.frameIndex(forSourceTime: editor.playbackStart)
        if index == plan.frames.count - 1 { index = 0 }
        playback = Task {
            let clock = ContinuousClock()
            // When the frame on show is due to be replaced. Kept as a running total so playback keeps time.
            var due = clock.now
            while !Task.isCancelled {
                let frame = plan.frames[index]
                editor.setPlayhead(frame.sourceTime)
                let shown = editor.playhead
                due += .seconds(frame.delay.seconds)
                try? await clock.sleep(until: due)
                // A playhead that is no longer where playback put it was moved by the user; carry on from there.
                if editor.playhead != shown {
                    index = plan.frameIndex(forSourceTime: editor.playbackStart)
                    due = clock.now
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
                errorMessage = "Export failed: \(error)"
            }
        }
    }

    /// Writes the current edit to `url`, replacing any file there. The caller has confirmed the destination.
    func export(to url: URL) async throws {
        guard let source, let plan = try plan() else { return }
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
