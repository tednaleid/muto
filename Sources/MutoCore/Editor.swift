// ABOUTME: The editor: the sole mutator of a project, with undo, redo, the playhead and the selection.
// ABOUTME: Views and the dev server call it; neither holds edit logic of its own.

@MainActor
public final class Editor {
    public let source: SourceInfo
    public private(set) var project: Project
    /// A source time. Session state: undo and redo do not move it.
    public private(set) var playhead: Time = .zero
    /// The position of the selected segment in `segments`. Session state, like the playhead.
    public private(set) var selectedSegment: Int?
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
        selectedSegment = nil
        onChange?()
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project)
        project = next
        selectedSegment = nil
        onChange?()
    }

    // MARK: Playhead

    public func setPlayhead(_ time: Time) {
        let clamped = min(max(time, .zero), source.duration)
        guard clamped != playhead else { return }
        playhead = clamped
        onChange?()
    }

    /// Moves by whole source frames. A step that would land in a cut, or outside the segments,
    /// lands on the nearest segment edge in the direction of travel, or goes nowhere if there is none.
    public func step(frames: Int) {
        let target = min(max(Time(seconds: playhead.seconds + Double(frames) * sourceFrameDuration), .zero), source.duration)
        let segments = self.segments
        if segments.contains(where: { $0.start <= target && target <= $0.end }) {
            setPlayhead(target)
        } else if frames > 0, let next = segments.first(where: { $0.start >= target }) {
            setPlayhead(next.start)
        } else if frames < 0, let previous = segments.last(where: { $0.end <= target }) {
            setPlayhead(previous.end)
        }
    }

    // MARK: Selection

    /// Selects the segment at `index` in `segments`, or nothing when there is no such segment.
    public func selectSegment(_ index: Int?) {
        let valid = index.flatMap { segments.indices.contains($0) ? $0 : nil }
        guard valid != selectedSegment else { return }
        selectedSegment = valid
        onChange?()
    }

    // MARK: Shared with the segment edits

    var sourceFrameDuration: Double {
        1 / (source.nominalFrameRate > 0 ? source.nominalFrameRate : 25)
    }

    /// Replaces the segments as one undo step, and sets the selection that goes with them.
    func apply(_ segments: [TimeRange], selecting selection: Int?) {
        var edited = project
        let whole = [TimeRange(start: .zero, end: source.duration)]
        edited.segments = segments == whole ? nil : segments
        guard edited != project else { return }
        selectedSegment = selection
        if projectAtGestureStart == nil {
            undoStack.append(project)
            redoStack.removeAll()
        }
        project = edited
        onChange?()
    }
}
