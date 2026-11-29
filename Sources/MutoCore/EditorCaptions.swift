// ABOUTME: Editor: adding, selecting, timing, placing, styling and deleting captions.
// ABOUTME: A place, size or colour is set for one caption, as its own, or for all, as the caption style.

/// Which captions a place, size or colour is set for.
public enum CaptionScope: Equatable, Sendable {
    /// The caption at this position in the project's captions, which keeps the value as its own.
    case caption(Int)
    /// Each selected caption, which keeps the value as its own.
    case selected
    /// Every caption: the value becomes the caption style, and no caption keeps one of its own.
    case all
}

extension Editor {
    /// How long a caption is when it is added, in seconds.
    public static let newCaptionLength = 2.0
    public static let newCaptionText = "Caption"

    /// Selects the caption at `index` in the project's captions, or nothing when there is no such caption.
    public func selectCaption(_ index: Int?) {
        let valid = index.flatMap { project.captions.indices.contains($0) ? $0 : nil }
        guard valid != selectedCaption || selectedCaptions.count > 1 || selectedSegment != nil || selectedCut != nil || selectedZoom != nil else { return }
        selectedCaptions = valid.map { [$0] } ?? []
        selectedCaption = valid
        selectedSegment = nil
        selectedCut = nil
        selectedZoom = nil
        onChange?()
    }

    /// Selects the caption at `index` along with those already selected, or takes it out of the selection if it is in it.
    public func toggleCaptionSelection(_ index: Int) {
        guard project.captions.indices.contains(index) else { return }
        selectedSegment = nil
        selectedCut = nil
        selectedZoom = nil
        if selectedCaptions.contains(index) {
            selectedCaptions.remove(index)
            if selectedCaption == index { selectedCaption = selectedCaptions.max() }
        } else {
            selectedCaptions.insert(index)
            selectedCaption = index
        }
        onChange?()
    }

    /// Adds a caption starting at `time`, or at the playhead, moved back if it would run past the end of the source,
    /// and selects it. A place given is the caption's own, and so are the size and colour of the caption selected last.
    public func addCaption(at time: Time? = nil, x: Double? = nil, y: Double? = nil) {
        let length = min(Self.newCaptionLength, source.duration.seconds)
        let start = min(max((time ?? playhead).seconds, 0), source.duration.seconds - length)
        let last = lastSelectedCaption.flatMap { project.captions.indices.contains($0) ? project.captions[$0] : nil }
        let caption = Caption(
            text: Self.newCaptionText, range: TimeRange(start: Time(seconds: start), end: Time(seconds: start + length)),
            x: x.map(fraction), y: y.map(fraction), size: last?.size, color: last?.color
        )
        selectedCaption = project.captions.count
        selectedSegment = nil
        selectedCut = nil
        selectedZoom = nil
        edit { $0.captions.append(caption) }
    }

    /// Adds captions read from elsewhere after those already there, as one undo step, and selects them.
    /// One that starts after the source ends is left out, and one that runs past its end stops there.
    /// One that is the same in every part as a caption already there is left out, so that reading a file twice adds nothing;
    /// a caption that was changed after it was read is no longer the same, and is added again.
    public func importCaptions(_ captions: [Caption]) {
        var fitting: [Caption] = []
        for var caption in captions where caption.range.start < source.duration {
            caption.range.end = min(caption.range.end, source.duration)
            if !project.captions.contains(caption), !fitting.contains(caption) { fitting.append(caption) }
        }
        guard !fitting.isEmpty else { return }
        let first = project.captions.count
        selectedSegment = nil
        selectedCut = nil
        selectedZoom = nil
        selectedCaptions = Set(first..<first + fitting.count)
        selectedCaption = first
        edit { $0.captions += fitting }
    }

    /// Selects every caption, so that a size or colour can be set for all of them as their own.
    public func selectAllCaptions() {
        guard !project.captions.isEmpty else { return }
        selectedSegment = nil
        selectedCut = nil
        selectedZoom = nil
        selectedCaptions = Set(project.captions.indices)
        if selectedCaption == nil { selectedCaption = project.captions.count - 1 }
        onChange?()
    }

    public func setCaptionText(_ index: Int, _ text: String) {
        change(index) { $0.text = text }
    }

    /// Moves the whole caption so that it starts at `start`, as near as the source allows.
    public func moveCaption(_ index: Int, toStart start: Time) {
        change(index) { caption in
            let length = caption.range.duration.seconds
            let clamped = min(max(start.seconds, 0), max(0, source.duration.seconds - length))
            caption.range = TimeRange(start: Time(seconds: clamped), end: Time(seconds: clamped + length))
        }
    }

    public func setCaptionStart(_ index: Int, to time: Time) {
        change(index) { caption in
            caption.range.start = Time(seconds: min(max(time.seconds, 0), caption.range.end.seconds - sourceFrameDuration))
        }
    }

    public func setCaptionEnd(_ index: Int, to time: Time) {
        change(index) { caption in
            caption.range.end = Time(seconds: max(min(time.seconds, source.duration.seconds), caption.range.start.seconds + sourceFrameDuration))
        }
    }

    /// Sets where the centre of the text lies, as fractions of the output frame.
    public func setCaptionPosition(x: Double, y: Double, for scope: CaptionScope) {
        let x = fraction(x)
        let y = fraction(y)
        style(scope) { $0.x = x; $0.y = y } own: { $0.x = x; $0.y = y } clear: { $0.x = nil; $0.y = nil }
    }

    /// Sets the height of the text as a fraction of the output's height, kept within the sizes a caption may have.
    public func setCaptionSize(_ size: Double, for scope: CaptionScope) {
        let size = min(max(size, captionSizeRange.lowerBound), captionSizeRange.upperBound)
        style(scope) { $0.size = size } own: { $0.size = size } clear: { $0.size = nil }
    }

    /// Sets the colour of the letters, written #RRGGBB. Anything else is ignored.
    public func setCaptionColor(_ color: String, for scope: CaptionScope) {
        guard CaptionColor(hex: color) != nil else { return }
        style(scope) { $0.color = color } own: { $0.color = color } clear: { $0.color = nil }
    }

    public func deleteCaption(_ index: Int) {
        deleteCaptions([index])
    }

    /// Removes every selected caption as one undo step.
    public func deleteSelectedCaptions() {
        deleteCaptions(selectedCaptions)
    }

    private func deleteCaptions(_ indexes: Set<Int>) {
        let removed = indexes.filter { project.captions.indices.contains($0) }
        guard !removed.isEmpty else { return }
        selectedCaption = nil
        // The positions of the captions that are left change, so none of them is remembered as the last selected.
        lastSelectedCaption = nil
        edit { project in
            for index in removed.sorted(by: >) {
                project.captions.remove(at: index)
            }
        }
    }

    private func fraction(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }

    private func change(_ index: Int, _ change: (inout Caption) -> Void) {
        guard project.captions.indices.contains(index) else { return }
        edit { change(&$0.captions[index]) }
    }

    /// For one caption, `own` sets the value on it. For all, `shared` sets it on the caption style and `clear` removes each caption's own.
    private func style(
        _ scope: CaptionScope, shared: (inout CaptionStyle) -> Void, own: (inout Caption) -> Void, clear: (inout Caption) -> Void
    ) {
        switch scope {
        case .caption(let index):
            change(index, own)
        case .selected:
            let selected = selectedCaptions.filter { project.captions.indices.contains($0) }
            edit { project in
                for index in selected {
                    own(&project.captions[index])
                }
            }
        case .all:
            edit { project in
                shared(&project.captionStyle)
                for index in project.captions.indices {
                    clear(&project.captions[index])
                }
            }
        }
    }

    func performCaptionEdit(_ action: EditorAction) {
        switch action {
        case .addCaption: addCaption()
        case .selectCaption(let index): selectCaption(index)
        case .setCaptionText(let index, let text): setCaptionText(index, text)
        case .moveCaption(let index, let start): moveCaption(index, toStart: start)
        case .setCaptionStart(let index, let time): setCaptionStart(index, to: time)
        case .setCaptionEnd(let index, let time): setCaptionEnd(index, to: time)
        default: performCaptionStyleEdit(action)
        }
    }

    private func performCaptionStyleEdit(_ action: EditorAction) {
        switch action {
        case .toggleCaptionSelection(let index): toggleCaptionSelection(index)
        case .setCaptionPosition(let scope, let x, let y): setCaptionPosition(x: x, y: y, for: scope)
        case .setCaptionSize(let scope, let size): setCaptionSize(size, for: scope)
        case .setCaptionColor(let scope, let color): setCaptionColor(color, for: scope)
        case .importCaptions(let captions): importCaptions(captions)
        case .selectAllCaptions: selectAllCaptions()
        default: performZoomEdit(action)
        }
    }
}

extension EditorAction {
    /// `caption-add`, `caption-select-all` and `select-caption` take no value, or for `select-caption` an index. `caption-move`, `caption-start` and `caption-end`
    /// take an index, then seconds. `caption-position` takes an index, then x and y; `caption-size` an index, then a size.
    /// `caption-style-position` and `caption-style-size` take the same without an index, and set the caption style.
    static func captionAction(name: String, values: [Double]) -> EditorAction? {
        switch (name, values.count) {
        case ("caption-add", 0): return .addCaption
        case ("select-caption", 0): return .selectCaption(nil)
        case ("caption-select-all", 0): return .selectAllCaptions
        case ("caption-style-position", 2): return .setCaptionPosition(.all, x: values[0], y: values[1])
        case ("caption-style-size", 1): return .setCaptionSize(.all, values[0])
        default: return indexedCaptionAction(name: name, values: values)
        }
    }

    private static func indexedCaptionAction(name: String, values: [Double]) -> EditorAction? {
        guard let first = values.first, let index = Int(exactly: first) else { return nil }
        switch (name, values.count) {
        case ("select-caption", 1): return .selectCaption(index)
        case ("caption-toggle", 1): return .toggleCaptionSelection(index)
        case ("caption-move", 2): return .moveCaption(index: index, Time(seconds: values[1]))
        case ("caption-start", 2): return .setCaptionStart(index: index, Time(seconds: values[1]))
        case ("caption-end", 2): return .setCaptionEnd(index: index, Time(seconds: values[1]))
        case ("caption-position", 3): return .setCaptionPosition(.caption(index), x: values[1], y: values[2])
        case ("caption-size", 2): return .setCaptionSize(.caption(index), values[1])
        default: return nil
        }
    }
}
