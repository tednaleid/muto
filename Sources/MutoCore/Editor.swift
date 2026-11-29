// ABOUTME: The editor: the sole mutator of a project, with undo, redo, the playhead and the selection.
// ABOUTME: Views and the dev server call it; neither holds edit logic of its own.

@MainActor
public final class Editor {
    public let source: SourceInfo
    public private(set) var project: Project
    /// A source time. Session state: undo and redo do not move it.
    public private(set) var playhead: Time = .zero
    /// The position of the selected segment in `segments`. Session state, like the playhead.
    public internal(set) var selectedSegment: Int?
    /// The position of the selected cut in `cuts`.
    public internal(set) var selectedCut: Int?
    /// The position of the selected zoom region in the project's regions. Nothing else is selected with it.
    public internal(set) var selectedZoom: Int?
    /// The position in the project's captions of the caption selected last. A segment or a cut is never selected with a caption.
    public internal(set) var selectedCaption: Int? {
        didSet {
            guard let selectedCaption else {
                selectedCaptions = []
                return
            }
            lastSelectedCaption = selectedCaption
            if !selectedCaptions.contains(selectedCaption) { selectedCaptions = [selectedCaption] }
        }
    }
    /// Every selected caption, `selectedCaption` among them.
    public internal(set) var selectedCaptions: Set<Int> = []
    /// The caption selected most recently, whether or not it still is. A new caption takes its size and colour.
    var lastSelectedCaption: Int?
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

    /// The removed ranges of the source: before the first segment, between segments, and after the last.
    public var cuts: [TimeRange] {
        MutoCore.cuts(around: segments, in: source.duration)
    }

    /// The segments as they were when the gesture in progress began, or as they are now.
    /// An edge drag is worked out from these, so dragging back undoes what dragging out did.
    var gestureSegments: [TimeRange] {
        projectAtGestureStart.map { normalizedSegments(of: $0, in: source) } ?? segments
    }

    /// Where playback starts: the playhead, or from a cut the start of the next segment, or failing that the first.
    public var playbackStart: Time {
        let segments = self.segments
        if segments.contains(where: { $0.start <= playhead && playhead <= $0.end }) { return playhead }
        return segments.first { $0.start >= playhead }?.start ?? segments.first?.start ?? .zero
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public func plan(timing: TimingModel) throws(ValidationFailure) -> RenderPlan {
        try MutoCore.plan(project, source: source, timing: timing)
    }

    // MARK: Undo and redo

    /// Edits made until `endGesture` undo as one step. Used while a handle is dragged.
    /// A gesture still open is ended first, so its edits keep their own step.
    public func beginGesture() {
        endGesture()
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
        duringGesture {
            guard let previous = undoStack.popLast() else { return }
            redoStack.append(project)
            project = previous
            clearSelection()
            onChange?()
        }
    }

    public func redo() {
        duringGesture {
            guard let next = redoStack.popLast() else { return }
            undoStack.append(project)
            project = next
            clearSelection()
            onChange?()
        }
    }

    /// Steps through the history when a gesture may be open, as when text is being typed: what the gesture has done so far
    /// becomes a step of its own, and the gesture carries on from where the history is left.
    private func duringGesture(_ step: () -> Void) {
        let wasOpen = projectAtGestureStart != nil
        endGesture()
        step()
        if wasOpen { projectAtGestureStart = project }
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

    private func clearSelection() {
        selectedSegment = nil
        selectedCut = nil
        selectedCaption = nil
        selectedZoom = nil
    }

    /// Selects the segment at `index` in `segments`, or nothing when there is no such segment.
    public func selectSegment(_ index: Int?) {
        let valid = index.flatMap { segments.indices.contains($0) ? $0 : nil }
        guard valid != selectedSegment || selectedCut != nil || selectedCaption != nil || selectedZoom != nil else { return }
        clearSelection()
        selectedSegment = valid
        onChange?()
    }

    /// Selects the cut at `index` in `cuts`, or nothing when there is no such cut.
    public func selectCut(_ index: Int?) {
        let valid = index.flatMap { cuts.indices.contains($0) ? $0 : nil }
        guard valid != selectedCut || selectedSegment != nil || selectedCaption != nil || selectedZoom != nil else { return }
        clearSelection()
        selectedCut = valid
        onChange?()
    }

    // MARK: Shared with the segment edits

    var sourceFrameDuration: Double {
        1 / (source.nominalFrameRate > 0 ? source.nominalFrameRate : 25)
    }

    /// Replaces the segments as one undo step, and sets the selection that goes with them.
    func apply(_ segments: [TimeRange], selecting selection: Int?) {
        let whole = [TimeRange(start: .zero, end: source.duration)]
        let kept = segments == whole ? nil : segments
        guard kept != project.segments else { return }
        clearSelection()
        selectedSegment = selection
        edit { $0.segments = kept }
    }

    /// Changes the project as one undo step. A change that leaves the project as it was does nothing.
    func edit(_ change: (inout Project) -> Void) {
        var edited = project
        change(&edited)
        guard edited != project else { return }
        if projectAtGestureStart == nil {
            undoStack.append(project)
            redoStack.removeAll()
        }
        project = edited
        onChange?()
    }
}
