// ABOUTME: An edit or playhead move named as a value, so it can be sent as text and performed later.
// ABOUTME: Keyboard shortcuts and the dev server both reach the editor through these.

public enum EditorAction: Equatable, Sendable {
    case setTrimStart(Time)
    case setTrimEnd(Time)
    case setTrimStartAtPlayhead
    case setTrimEndAtPlayhead
    case setPlayhead(Time)
    case step(frames: Int)
    case undo
    case redo

    /// Trim actions with no value act at the playhead. `step` with no value steps one frame forward.
    public init?(name: String, value: Double?) {
        switch (name, value) {
        case ("trim-start", let seconds?): self = .setTrimStart(Time(seconds: seconds))
        case ("trim-start", nil): self = .setTrimStartAtPlayhead
        case ("trim-end", let seconds?): self = .setTrimEnd(Time(seconds: seconds))
        case ("trim-end", nil): self = .setTrimEndAtPlayhead
        case ("playhead", let seconds?): self = .setPlayhead(Time(seconds: seconds))
        case ("step", let frames): self = .step(frames: Int(frames ?? 1))
        case ("undo", _): self = .undo
        case ("redo", _): self = .redo
        default: return nil
        }
    }
}

extension Editor {
    public func perform(_ action: EditorAction) {
        switch action {
        case .setTrimStart(let time): setTrimStart(time)
        case .setTrimEnd(let time): setTrimEnd(time)
        case .setTrimStartAtPlayhead: setTrimStartAtPlayhead()
        case .setTrimEndAtPlayhead: setTrimEndAtPlayhead()
        case .setPlayhead(let time): setPlayhead(time)
        case .step(let frames): step(frames: frames)
        case .undo: undo()
        case .redo: redo()
        }
    }
}
