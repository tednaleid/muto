// ABOUTME: The editor's segment edits: split, delete, and trimming one segment or the whole edit.
// ABOUTME: Every one of them keeps segments sorted, apart, and at least one source frame long.

/// Absorbs floating-point error when a length is compared with one source frame.
private let lengthTolerance = timeTolerance

extension Editor {
    /// A segment never becomes shorter than one source frame.
    private var shortestSegment: Double { sourceFrameDuration }

    // MARK: Splitting and deleting

    /// Divides the segment containing `time` in two. Does nothing in a cut,
    /// or where either part would be shorter than one source frame.
    public func split(at time: Time) {
        var segments = self.segments
        guard let index = segments.firstIndex(where: { $0.contains(time) }) else { return }
        let segment = segments[index]
        let shortest = shortestSegment - lengthTolerance
        guard time.seconds - segment.start.seconds >= shortest, segment.end.seconds - time.seconds >= shortest else { return }
        segments[index] = TimeRange(start: segment.start, end: time)
        segments.insert(TimeRange(start: time, end: segment.end), at: index + 1)
        let selection = selectedSegment.flatMap { $0 == index ? nil : ($0 > index ? $0 + 1 : $0) }
        apply(segments, selecting: selection)
    }

    public func splitAtPlayhead() {
        split(at: playhead)
    }

    /// Removes the selected segment, leaving a cut. The only segment cannot be removed.
    public func deleteSelectedSegment() {
        var segments = self.segments
        guard let index = selectedSegment, segments.indices.contains(index), segments.count > 1 else { return }
        let removed = segments.remove(at: index)
        apply(segments, selecting: nil)
        if removed.start <= playhead, playhead <= removed.end {
            setPlayhead(index < segments.count ? segments[index].start : segments[index - 1].end)
        }
    }

    /// Makes the segment at `index` and the one after it into one, restoring any cut between them.
    public func joinSegment(_ index: Int) {
        var segments = self.segments
        guard segments.indices.contains(index), segments.indices.contains(index + 1) else { return }
        segments[index].end = segments[index + 1].end
        segments.remove(at: index + 1)
        apply(segments, selecting: index)
    }

    /// Restores the selected cut: the segments on either side of it become one, or the segment
    /// beside it grows to the start or the end of the source.
    public func restoreSelectedCut() {
        var segments = self.segments
        guard let selected = selectedCut, cuts.indices.contains(selected) else { return }
        let cut = cuts[selected]
        let before = segments.lastIndex { $0.end <= cut.start }
        let after = segments.firstIndex { $0.start >= cut.end }
        switch (before, after) {
        case (let before?, _?):
            joinSegment(before)
        case (let before?, nil):
            segments[before].end = cut.end
            apply(segments, selecting: before)
        case (nil, let after?):
            segments[after].start = cut.start
            apply(segments, selecting: after)
        case (nil, nil):
            break
        }
    }

    /// Acts on whatever is selected: a caption or a segment is removed, a cut is restored.
    public func deleteSelection() {
        if selectedZoom != nil {
            deleteSelectedZoom()
        } else if selectedCaption != nil {
            deleteSelectedCaptions()
        } else if selectedCut != nil {
            restoreSelectedCut()
        } else {
            deleteSelectedSegment()
        }
    }

    // MARK: Trimming one segment

    /// Moves the start of one segment. Moved earlier, it takes back a cut and stops at the segment before;
    /// if the two touched to begin with, it pushes that segment's end back instead, as far as one source frame.
    public func setStart(ofSegment index: Int, to time: Time) {
        var segments = editableSegments
        guard segments.indices.contains(index) else { return }
        var earliest = Time.zero
        if index > 0 {
            let before = segments[index - 1]
            let touches = abs(before.end.seconds - segments[index].start.seconds) <= lengthTolerance
            earliest = touches ? Time(seconds: before.start.seconds + shortestSegment) : before.end
        }
        let latest = Time(seconds: segments[index].end.seconds - shortestSegment)
        segments[index].start = min(max(time, earliest), latest)
        if index > 0 { segments[index - 1].end = min(segments[index - 1].end, segments[index].start) }
        apply(segments, selecting: selectedSegment)
    }

    /// Moves the end of one segment. Moved later, it takes back a cut and stops at the segment after;
    /// if the two touched to begin with, it pushes that segment's start on instead, as far as one source frame.
    public func setEnd(ofSegment index: Int, to time: Time) {
        var segments = editableSegments
        guard segments.indices.contains(index) else { return }
        var latest = source.duration
        if index + 1 < segments.count {
            let after = segments[index + 1]
            let touches = abs(after.start.seconds - segments[index].end.seconds) <= lengthTolerance
            latest = touches ? Time(seconds: after.end.seconds - shortestSegment) : after.start
        }
        let earliest = Time(seconds: segments[index].start.seconds + shortestSegment)
        segments[index].end = max(min(time, latest), earliest)
        if index + 1 < segments.count { segments[index + 1].start = max(segments[index + 1].start, segments[index].end) }
        apply(segments, selecting: selectedSegment)
    }

    /// The segments an edge move starts from: those at the start of the gesture in progress, while they
    /// still match the current ones in number.
    private var editableSegments: [TimeRange] {
        let current = self.segments
        let atStart = gestureSegments
        return atStart.count == current.count ? atStart : current
    }

    // MARK: Trimming the whole edit

    /// Removes everything before `time`. Before the first segment, it extends that segment instead.
    public func setTrimStart(_ time: Time) {
        let segments = self.segments
        guard let last = segments.last else { return }
        let start = min(max(time, .zero), Time(seconds: last.end.seconds - shortestSegment))
        var kept = segments.filter { $0.end.seconds - start.seconds >= shortestSegment - lengthTolerance }
        if kept.count == segments.count || kept[0].start < start {
            kept[0].start = start
        }
        apply(kept, selecting: kept.count == segments.count ? selectedSegment : nil)
    }

    /// Removes everything after `time`. After the last segment, it extends that segment instead.
    public func setTrimEnd(_ time: Time) {
        let segments = self.segments
        guard let first = segments.first else { return }
        let end = max(min(time, source.duration), Time(seconds: first.start.seconds + shortestSegment))
        var kept = segments.filter { end.seconds - $0.start.seconds >= shortestSegment - lengthTolerance }
        if kept.count == segments.count || kept[kept.count - 1].end > end {
            kept[kept.count - 1].end = end
        }
        apply(kept, selecting: kept.count == segments.count ? selectedSegment : nil)
    }

    public func setTrimStartAtPlayhead() {
        setTrimStart(playhead)
    }

    public func setTrimEndAtPlayhead() {
        setTrimEnd(playhead)
    }
}
