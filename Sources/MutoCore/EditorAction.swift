// ABOUTME: An edit or playhead move named as a value, so it can be sent as text and performed later.
// ABOUTME: Keyboard shortcuts and the dev server both reach the editor through these.

public enum EditorAction: Equatable, Sendable {
    case setTrimStart(Time)
    case setTrimEnd(Time)
    case setTrimStartAtPlayhead
    case setTrimEndAtPlayhead
    case split(Time)
    case splitAtPlayhead
    case selectSegment(Int?)
    case deleteSelectedSegment
    case selectCut(Int?)
    case joinSegment(Int)
    case deleteSelection
    case setSegmentStart(index: Int, Time)
    case setSegmentEnd(index: Int, Time)
    case setPlayhead(Time)
    case step(frames: Int)
    case undo
    case redo
    case setOutputWidth(Int)
    case setOutputHeight(Int)
    case setOutputScale(Double)
    case setFrameRate(FrameRate?)
    case setLoop(LoopMode)
    case setQuality(Int)
    case setSpeed(Double)
    case setCrop(PixelRect?)
    case addCaption
    case selectCaption(Int?)
    case toggleCaptionSelection(Int)
    case setCaptionText(index: Int, String)
    case moveCaption(index: Int, Time)
    case setCaptionStart(index: Int, Time)
    case setCaptionEnd(index: Int, Time)
    case setCaptionPosition(CaptionScope, x: Double, y: Double)
    case setCaptionSize(CaptionScope, Double)
    case setCaptionColor(CaptionScope, String)
    case importCaptions([Caption])
    case selectAllCaptions
    case addZoom
    case selectZoom(Int?)
    case moveZoom(index: Int, Time)
    case setZoomStart(index: Int, Time)
    case setZoomEnd(index: Int, Time)
    case setZoomScale(index: Int, Double)
    case setZoomCenter(index: Int, x: Double, y: Double)
    case setZoomViewport(index: Int, scale: Double, x: Double, y: Double)

    /// Trim and split actions with no value act at the playhead. `step` with no value steps one frame forward.
    /// `select` with no value selects nothing. `select-cut` and `join` take an index. `segment-start` and `segment-end` take an index, then seconds.
    /// `width` and `height` take pixels, `scale` a multiple of the source's size, `speed` a multiple of the source's speed, and `fps` a rate or no value for the default.
    /// `crop` takes x, y, width and height in source pixels, or no values to remove the crop.
    public init?(name: String, values: [Double]) {
        guard values.allSatisfy(\.isFinite) else { return nil }
        if let action = Self.withoutValues(name: name, values: values) ?? Self.segmentAction(name: name, values: values)
            ?? Self.outputAction(name: name, values: values) ?? Self.cropAction(name: name, values: values)
            ?? Self.captionAction(name: name, values: values) ?? Self.zoomAction(name: name, values: values) {
            self = action
            return
        }
        guard values.count == 1 else { return nil }
        switch name {
        case "trim-start": self = .setTrimStart(Time(seconds: values[0]))
        case "trim-end": self = .setTrimEnd(Time(seconds: values[0]))
        case "playhead": self = .setPlayhead(Time(seconds: values[0]))
        case "step":
            guard let frames = Int(exactly: values[0]) else { return nil }
            self = .step(frames: frames)
        case "split": self = .split(Time(seconds: values[0]))
        default: return nil
        }
    }

    private static func withoutValues(name: String, values: [Double]) -> EditorAction? {
        guard values.isEmpty else { return nil }
        switch name {
        case "trim-start": return .setTrimStartAtPlayhead
        case "trim-end": return .setTrimEndAtPlayhead
        case "step": return .step(frames: 1)
        case "split": return .splitAtPlayhead
        case "select": return .selectSegment(nil)
        case "delete": return .deleteSelection
        case "undo": return .undo
        case "redo": return .redo
        default: return nil
        }
    }

    private static func outputAction(name: String, values: [Double]) -> EditorAction? {
        switch (name, values.first, values.count) {
        case ("fps", nil, 0): return .setFrameRate(nil)
        case ("fps", let rate?, 1): return .setFrameRate(.fixed(rate))
        case ("scale", let scale?, 1): return .setOutputScale(scale)
        case ("speed", let speed?, 1): return .setSpeed(speed)
        case ("width", let width?, 1): return Int(exactly: width).map(EditorAction.setOutputWidth)
        case ("height", let height?, 1): return Int(exactly: height).map(EditorAction.setOutputHeight)
        case ("quality", let quality?, 1): return Int(exactly: quality).map(EditorAction.setQuality)
        case (_, nil, 0) where name.hasPrefix("loop-"): return LoopMode(rawValue: String(name.dropFirst(5))).map(EditorAction.setLoop)
        default: return nil
        }
    }

    private static func cropAction(name: String, values: [Double]) -> EditorAction? {
        guard name == "crop" else { return nil }
        if values.isEmpty { return .setCrop(nil) }
        let whole = values.compactMap { Int(exactly: $0) }
        guard values.count == 4, whole.count == 4 else { return nil }
        return .setCrop(PixelRect(x: whole[0], y: whole[1], width: whole[2], height: whole[3]))
    }

    private static func segmentAction(name: String, values: [Double]) -> EditorAction? {
        guard let first = values.first, let index = Int(exactly: first) else { return nil }
        switch (name, values.count) {
        case ("select", 1): return .selectSegment(index)
        case ("select-cut", 1): return .selectCut(index)
        case ("join", 1): return .joinSegment(index)
        case ("segment-start", 2): return .setSegmentStart(index: index, Time(seconds: values[1]))
        case ("segment-end", 2): return .setSegmentEnd(index: index, Time(seconds: values[1]))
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
        default: performSegmentEdit(action)
        }
    }

    private func performSegmentEdit(_ action: EditorAction) {
        switch action {
        case .split(let time): split(at: time)
        case .splitAtPlayhead: splitAtPlayhead()
        case .selectSegment(let index): selectSegment(index)
        case .deleteSelectedSegment: deleteSelectedSegment()
        case .selectCut(let index): selectCut(index)
        case .joinSegment(let index): joinSegment(index)
        case .deleteSelection: deleteSelection()
        case .setSegmentStart(let index, let time): setStart(ofSegment: index, to: time)
        case .setSegmentEnd(let index, let time): setEnd(ofSegment: index, to: time)
        default: performOutputEdit(action)
        }
    }

    private func performOutputEdit(_ action: EditorAction) {
        switch action {
        case .setOutputWidth(let width): setOutputWidth(width)
        case .setOutputHeight(let height): setOutputHeight(height)
        case .setOutputScale(let scale): setOutputScale(scale)
        case .setFrameRate(let rate): setFrameRate(rate)
        case .setLoop(let loop): setLoop(loop)
        case .setQuality(let quality): setQuality(quality)
        case .setSpeed(let speed): setSpeed(speed)
        case .setCrop(let crop): setCrop(crop)
        default: performCaptionEdit(action)
        }
    }
}
