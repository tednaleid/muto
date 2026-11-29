// ABOUTME: Editor: adding, selecting, timing, placing, scaling and deleting zoom regions.
// ABOUTME: Regions never overlap, so one is moved or stretched only as far as the regions beside it.

/// The scales a zoom region is given by the editor.
public let zoomScaleRange = 1.0...10.0

/// A viewport as the editor sets it: a scale, and a centre as fractions of the crop.
public struct ZoomPlace: Equatable, Sendable {
    public var scale: Double
    public var x: Double
    public var y: Double
}

/// A corner of a viewport that stays where it is while the opposite corner is dragged, as fractions of the crop.
/// `rightward` and `downward` say which way from it the viewport lies.
public struct ZoomAnchor: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var rightward: Bool
    public var downward: Bool

    public init(x: Double, y: Double, rightward: Bool, downward: Bool) {
        self.x = x
        self.y = y
        self.rightward = rightward
        self.downward = downward
    }

    /// The viewport when the opposite corner is dragged toward a point. It keeps the crop's shape, stays inside the crop,
    /// and is no smaller than the largest scale gives.
    public func place(draggedTowardX towardX: Double, y towardY: Double) -> ZoomPlace {
        let across = rightward ? 1.0 : -1.0
        let down = downward ? 1.0 : -1.0
        // The viewport has the crop's shape, so it is as wide a fraction of the crop as it is tall.
        let room = min(rightward ? 1 - x : x, downward ? 1 - y : y)
        let asked = max(across * (towardX - x), down * (towardY - y))
        let side = max(min(asked, room, 1), 1 / zoomScaleRange.upperBound)
        return ZoomPlace(scale: 1 / side, x: x + across * side / 2, y: y + down * side / 2)
    }
}

extension Editor {
    /// How long a zoom region is when it is added, in seconds, and its scale.
    public static let newZoomLength = 2.0
    public static let newZoomScale = 2.0

    /// Selects the zoom region at `index` in the project's regions, or nothing when there is no such region.
    public func selectZoom(_ index: Int?) {
        let valid = index.flatMap { project.zoom.indices.contains($0) ? $0 : nil }
        guard valid != selectedZoom || selectedSegment != nil || selectedCut != nil || selectedCaption != nil else { return }
        selectedSegment = nil
        selectedCut = nil
        selectedCaption = nil
        selectedZoom = valid
        onChange?()
    }

    /// Adds a region starting at `time`, or at the playhead, ending sooner where another region or the end of the source is in the way,
    /// and selects it. Where a region already is, that one is selected. At a scale of 1 it shows the whole crop, for a drag to make smaller.
    public func addZoom(at time: Time? = nil, scale: Double = Editor.newZoomScale) {
        let start = min(max(time ?? playhead, .zero), source.duration)
        if let index = project.zoom.firstIndex(where: { $0.range.contains(start) }) {
            selectZoom(index)
            return
        }
        let limit = project.zoom.map(\.range.start).filter { $0 > start }.min() ?? source.duration
        let end = min(Time(seconds: start.seconds + Self.newZoomLength), limit)
        guard end.seconds - start.seconds >= sourceFrameDuration else { return }
        selectedSegment = nil
        selectedCut = nil
        selectedCaption = nil
        selectedZoom = project.zoom.count
        edit { $0.zoom.append(ZoomRegion(range: TimeRange(start: start, end: end), scale: scale)) }
    }

    /// Moves the whole region so that it starts at `start`, as near as the regions beside it and the source allow.
    public func moveZoom(_ index: Int, toStart start: Time) {
        change(index) { region, room in
            let length = region.range.duration.seconds
            let clamped = min(max(start.seconds, room.lowerBound), max(room.lowerBound, room.upperBound - length))
            region.range = TimeRange(start: Time(seconds: clamped), end: Time(seconds: clamped + length))
        }
    }

    public func setZoomStart(_ index: Int, to time: Time) {
        change(index) { region, room in
            region.range.start = Time(seconds: min(max(time.seconds, room.lowerBound), region.range.end.seconds - sourceFrameDuration))
        }
    }

    public func setZoomEnd(_ index: Int, to time: Time) {
        change(index) { region, room in
            region.range.end = Time(seconds: max(min(time.seconds, room.upperBound), region.range.start.seconds + sourceFrameDuration))
        }
    }

    public func setZoomScale(_ index: Int, _ scale: Double) {
        guard project.zoom.indices.contains(index) else { return }
        setZoomViewport(index, scale: scale, x: project.zoom[index].centerX, y: project.zoom[index].centerY)
    }

    /// Sets the centre of the viewport, as fractions of the crop.
    public func setZoomCenter(_ index: Int, x: Double, y: Double) {
        guard project.zoom.indices.contains(index) else { return }
        setZoomViewport(index, scale: project.zoom[index].scale, x: x, y: y)
    }

    /// Sets the scale and the centre together. The scale is kept within the editor's range, and the centre where the viewport lies inside the crop.
    public func setZoomViewport(_ index: Int, scale: Double, x: Double, y: Double) {
        let scale = min(max(scale, zoomScaleRange.lowerBound), zoomScaleRange.upperBound)
        let half = 0.5 / scale
        change(index) { region, _ in
            region.scale = scale
            region.centerX = min(max(x, half), 1 - half)
            region.centerY = min(max(y, half), 1 - half)
        }
    }

    public func deleteSelectedZoom() {
        guard let index = selectedZoom, project.zoom.indices.contains(index) else { return }
        selectedZoom = nil
        edit { $0.zoom.remove(at: index) }
    }

    /// Removes the region at `index` when it shows the whole crop, which is no zoom.
    public func dropZoomShowingWholeCrop(_ index: Int) {
        guard project.zoom.indices.contains(index), project.zoom[index].scale <= 1 else { return }
        selectZoom(index)
        deleteSelectedZoom()
    }

    /// Changes one region, given the source time it has room in: from the end of the region before it to the start of the one after.
    private func change(_ index: Int, _ change: (inout ZoomRegion, ClosedRange<Double>) -> Void) {
        guard project.zoom.indices.contains(index) else { return }
        let range = project.zoom[index].range
        let others = project.zoom.indices.filter { $0 != index }.map { project.zoom[$0].range }
        let from = others.map(\.end).filter { $0 <= range.start }.max() ?? .zero
        let until = others.map(\.start).filter { $0 >= range.end }.min() ?? source.duration
        edit { change(&$0.zoom[index], from.seconds...max(from.seconds, until.seconds)) }
    }

    func performZoomEdit(_ action: EditorAction) {
        switch action {
        case .addZoom: addZoom()
        case .selectZoom(let index): selectZoom(index)
        case .moveZoom(let index, let start): moveZoom(index, toStart: start)
        case .setZoomStart(let index, let time): setZoomStart(index, to: time)
        case .setZoomEnd(let index, let time): setZoomEnd(index, to: time)
        case .setZoomScale(let index, let scale): setZoomScale(index, scale)
        case .setZoomCenter(let index, let x, let y): setZoomCenter(index, x: x, y: y)
        case .setZoomViewport(let index, let scale, let x, let y): setZoomViewport(index, scale: scale, x: x, y: y)
        default: break
        }
    }
}

extension EditorAction {
    /// `zoom-add` and `select-zoom` take no value, or for `select-zoom` an index. `zoom-move`, `zoom-start` and `zoom-end` take an index, then seconds.
    /// `zoom-scale` takes an index, then a scale; `zoom-center` an index, then x and y as fractions of the crop.
    static func zoomAction(name: String, values: [Double]) -> EditorAction? {
        switch (name, values.count) {
        case ("zoom-add", 0): return .addZoom
        case ("select-zoom", 0): return .selectZoom(nil)
        default: return indexedZoomAction(name: name, values: values)
        }
    }

    private static func indexedZoomAction(name: String, values: [Double]) -> EditorAction? {
        guard let first = values.first, let index = Int(exactly: first) else { return nil }
        switch (name, values.count) {
        case ("select-zoom", 1): return .selectZoom(index)
        case ("zoom-move", 2): return .moveZoom(index: index, Time(seconds: values[1]))
        case ("zoom-start", 2): return .setZoomStart(index: index, Time(seconds: values[1]))
        case ("zoom-end", 2): return .setZoomEnd(index: index, Time(seconds: values[1]))
        case ("zoom-scale", 2): return .setZoomScale(index: index, values[1])
        case ("zoom-center", 3): return .setZoomCenter(index: index, x: values[1], y: values[2])
        default: return nil
        }
    }
}
