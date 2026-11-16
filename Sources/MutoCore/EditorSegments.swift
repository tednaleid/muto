// ABOUTME: The editor's segment edits: split, delete, and trimming one segment or the whole edit.
// ABOUTME: Every one of them keeps segments sorted, apart, and at least one source frame long.

/// Absorbs floating-point error when a length is compared with one source frame.
private let lengthTolerance = 1e-9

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

    // MARK: Trimming one segment

    /// Moves the start of one segment, no further than the segment before it or the start of the source.
    public func setStart(ofSegment index: Int, to time: Time) {
        var segments = self.segments
        guard segments.indices.contains(index) else { return }
        let earliest = index > 0 ? segments[index - 1].end : .zero
        let latest = Time(seconds: segments[index].end.seconds - shortestSegment)
        segments[index].start = min(max(time, earliest), latest)
        apply(segments, selecting: selectedSegment)
    }

    /// Moves the end of one segment, no further than the segment after it or the end of the source.
    public func setEnd(ofSegment index: Int, to time: Time) {
        var segments = self.segments
        guard segments.indices.contains(index) else { return }
        let latest = index + 1 < segments.count ? segments[index + 1].start : source.duration
        let earliest = Time(seconds: segments[index].start.seconds + shortestSegment)
        segments[index].end = max(min(time, latest), earliest)
        apply(segments, selecting: selectedSegment)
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
