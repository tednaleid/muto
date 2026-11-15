// ABOUTME: The editor: the sole mutator of a project, with undo, redo and the playhead.
// ABOUTME: Views and the dev server call it; neither holds edit logic of its own.

@MainActor
public final class Editor {
    public let source: SourceInfo
    public private(set) var project: Project
    /// A source time. Session state: undo and redo do not move it.
    public private(set) var playhead: Time = .zero
    public var onChange: (() -> Void)?

    private var undoStack: [Project] = []
    private var redoStack: [Project] = []
    private var projectAtGestureStart: Project?

    public init(source: SourceInfo, project: Project = Project()) {
        self.source = source
        self.project = project
    }

    public var segments: [TimeRange] {
        normalizedSegments(of: project, in: source)
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public func plan(timing: TimingModel) throws(ValidationFailure) -> RenderPlan {
        try MutoCore.plan(project, source: source, timing: timing)
    }

    // MARK: Trimming

    public func setTrimStart(_ time: Time) {
        var segments = self.segments
        guard let first = segments.first else { return }
        let latest = Time(seconds: first.end.seconds - shortestSegment)
        segments[0].start = min(max(time, .zero), latest)
        apply(segments)
    }

    public func setTrimEnd(_ time: Time) {
        var segments = self.segments
        guard let last = segments.last else { return }
        let earliest = Time(seconds: last.start.seconds + shortestSegment)
        segments[segments.count - 1].end = max(min(time, source.duration), earliest)
        apply(segments)
    }

    public func setTrimStartAtPlayhead() {
        setTrimStart(playhead)
    }

    public func setTrimEndAtPlayhead() {
        setTrimEnd(playhead)
    }

    // MARK: Undo and redo

    /// Edits made until `endGesture` undo as one step. Used while a handle is dragged.
    public func beginGesture() {
        projectAtGestureStart = project
    }

    public func endGesture() {
        guard let start = projectAtGestureStart else { return }
        projectAtGestureStart = nil
        if start != project {
            undoStack.append(start)
            redoStack.removeAll()
        }
    }

    public func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(project)
        project = previous
        onChange?()
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project)
        project = next
        onChange?()
    }

    // MARK: Playhead

    public func setPlayhead(_ time: Time) {
        let clamped = min(max(time, .zero), source.duration)
        guard clamped != playhead else { return }
        playhead = clamped
        onChange?()
    }

    public func step(frames: Int) {
        setPlayhead(Time(seconds: playhead.seconds + Double(frames) * sourceFrameDuration))
    }

    // MARK: Private

    private var sourceFrameDuration: Double {
        1 / (source.nominalFrameRate > 0 ? source.nominalFrameRate : 25)
    }

    /// A segment never becomes shorter than one source frame.
    private var shortestSegment: Double { sourceFrameDuration }

    private func apply(_ segments: [TimeRange]) {
        var edited = project
        let whole = [TimeRange(start: .zero, end: source.duration)]
        edited.segments = segments == whole ? nil : segments
        guard edited != project else { return }
        if projectAtGestureStart == nil {
            undoStack.append(project)
            redoStack.removeAll()
        }
        project = edited
        onChange?()
    }
}
