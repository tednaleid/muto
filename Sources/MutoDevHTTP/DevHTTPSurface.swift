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
    public var canUndo: Bool
    public var canRedo: Bool
    public var isPlaying: Bool
    public var isExporting: Bool
    public var lastError: String?

    public init(
        sourcePath: String? = nil, source: SourceInfo? = nil, playheadSeconds: Double = 0, segments: [[Double]] = [],
        selectedSegment: Int? = nil, canUndo: Bool = false, canRedo: Bool = false, isPlaying: Bool = false, isExporting: Bool = false,
        lastError: String? = nil
    ) {
        self.sourcePath = sourcePath
        self.source = source
        self.playheadSeconds = playheadSeconds
        self.segments = segments
        self.selectedSegment = selectedSegment
        self.canUndo = canUndo
        self.canRedo = canRedo
        self.isPlaying = isPlaying
        self.isExporting = isExporting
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
    /// A PNG of the window's content, or nil when there is no window.
    func screenshotPNG() -> Data?
}
#endif
