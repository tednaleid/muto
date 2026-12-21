// ABOUTME: The port for everything the dev server may read from, or do to, the running app.
// ABOUTME: The app implements it over its editor; tests use a recording fake.

#if DEBUG
import Foundation
import MutoCore

public struct DevState: Codable, Equatable, Sendable {
    public var sourcePath: String?
    public var source: SourceInfo?
    public var playheadSeconds: Double
    /// Each segment as [start, end] in source seconds.
    public var segments: [[Double]]
    /// The position of the selected segment in `segments`.
    public var selectedSegment: Int?
    /// The position of the selected cut among the cuts.
    public var selectedCut: Int?
    /// The tool in use: `select`, `blade`, `crop`, `text` or `zoom`.
    public var tool: String
    public var canUndo: Bool
    public var canRedo: Bool
    public var isPlaying: Bool
    public var isExporting: Bool
    /// True while a text field has the keyboard.
    public var isTyping: Bool
    public var showsSettings: Bool
    /// The rectangle being drawn with the crop tool, in source pixels.
    public var cropDraft: PixelRect?
    /// The position of the selected caption in the project's captions.
    public var selectedCaption: Int?
    public var selectedZoom: Int?
    /// Every selected caption, in order of position.
    public var selectedCaptions: [Int] = []
    /// How many times the output's own speed playback runs at: negative when it plays backward, and 0 when nothing plays.
    public var playbackRate = 0.0
    /// How many edit windows are open. Everything else here is of the one in front.
    public var windowCount = 1
    /// How far the fetch of a video has got, from 0 to 1, while one runs.
    public var fetchProgress: Double?
    /// The title of the video being fetched, once it is known.
    public var fetchTitle: String?
    /// Whether the app is in front of every other app, and whether the front edit window has the keyboard. Input needs both.
    public var appIsActive = false
    public var windowIsKey = false
    /// The subtitle file the app is offering to import.
    public var subtitleOffer: String?
    /// Whether the source has sound, whether it is on and how loud, and the source time of the sound being heard.
    public var hasSound = false
    public var soundIsOn = false
    public var soundVolume = 0.0
    public var heardSoundSeconds: Double?
    /// How the last run of playback went, or the one in progress: the screen's refreshes each second, how many frames
    /// stayed on show for each number of refreshes, and how many frames went on show after the refresh they were due at.
    public var playbackRefreshRate: Double?
    public var playbackFramesHeldForRefreshes: [String: Int]?
    public var playbackLateFrames: Int?
    /// The estimated size of the export in bytes, and whether it is for the project as it is now.
    public var sizeBytes: Int?
    public var sizeIsExact = false
    public var sizeIsCurrent = false
    /// Whether the GIF preview has been asked for, whether it is on show, and how far the encoding has got, 0 to 1, while it runs.
    public var wantsGIFPreview = false
    public var showsGIFPreview = false
    public var encodingProgress: Double?
    /// The window's title, whether the edit has changes kept nowhere, and the notice on show with its kind.
    public var windowTitle = ""
    public var hasUnsavedEdits = false
    public var notice: String?
    public var noticeKind: String?
    /// How many outputs have been put on the clipboard since launch.
    public var copiedOutputs = 0
    public var lastError: String?

    public init(
        sourcePath: String? = nil, source: SourceInfo? = nil, playheadSeconds: Double = 0, segments: [[Double]] = [],
        selectedSegment: Int? = nil, selectedCut: Int? = nil, tool: String = "select", canUndo: Bool = false, canRedo: Bool = false,
        isPlaying: Bool = false, isExporting: Bool = false, isTyping: Bool = false, showsSettings: Bool = false, lastError: String? = nil
    ) {
        self.sourcePath = sourcePath
        self.source = source
        self.playheadSeconds = playheadSeconds
        self.segments = segments
        self.selectedSegment = selectedSegment
        self.selectedCut = selectedCut
        self.tool = tool
        self.canUndo = canUndo
        self.canRedo = canRedo
        self.isPlaying = isPlaying
        self.isExporting = isExporting
        self.isTyping = isTyping
        self.showsSettings = showsSettings
        self.lastError = lastError
    }
}

@MainActor
public protocol DevHTTPSurface: AnyObject {
    func state() -> DevState
    /// Nil when no source is open.
    func project() -> Project?
    /// Nil when no source is open.
    func plan() throws -> RenderPlan?
    func open(path: String) async throws
    /// Returns false when no source is open.
    func perform(_ action: EditorAction) -> Bool
    func setPlaying(_ playing: Bool)
    func export(toPath path: String, overwrite: Bool) async throws
    /// Chooses the tool by its name: select, blade, crop, text or zoom. Returns false when there is no such tool.
    func setTool(_ name: String) -> Bool
    /// Writes the edit as a project file.
    func saveProject(toPath path: String, overwrite: Bool) throws
    /// A PNG of the window's content, or nil when there is no window.
    func screenshotPNG() -> Data?
    /// Sends input to the window as if from the keyboard or pointer, and returns once the app has handled it.
    /// Returns false when the window is not in front of every other app's: input to a window behind is partly dropped.
    func send(_ input: DevInput) async -> Bool
}
#endif
