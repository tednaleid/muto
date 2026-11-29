// ABOUTME: The planner: turns a project and the facts about its source into a render plan.
// ABOUTME: A pure function, and the only place where sampling and delay rounding happen.

/// Frame rates at or below this need no reduction by default.
private let defaultFrameRateCeiling = 30.0
private let fallbackFrameRate = 25.0
/// Absorbs floating-point error when a duration is a whole number of frames, or a frame ends where a segment starts.
private let frameCountTolerance = 1e-9

/// The project's segments, clamped to the source, without empty ones, sorted by start.
public func normalizedSegments(of project: Project, in source: SourceInfo) -> [TimeRange] {
    let whole = TimeRange(start: .zero, end: source.duration)
    return (project.segments ?? [whole])
        .map { TimeRange(start: max($0.start, .zero), end: min($0.end, source.duration)) }
        .filter { !$0.isEmpty }
        .sorted { $0.start < $1.start }
}

/// Maps a position along the segments laid end to end back to source time.
public func sourceTime(atEditedTime editedTime: Time, in segments: [TimeRange]) -> Time {
    var remaining = editedTime.seconds
    for segment in segments {
        let length = segment.duration.seconds
        if remaining < length {
            return Time(seconds: segment.start.seconds + remaining)
        }
        remaining -= length
    }
    return segments.last?.end ?? .zero
}

/// Divides the source rate by the smallest whole number that brings it to the ceiling or below,
/// so that source frames are skipped evenly.
public func defaultFrameRate(forNominalRate nominalRate: Double) -> Double {
    guard nominalRate > 0 else { return fallbackFrameRate }
    let divisor = (nominalRate / defaultFrameRateCeiling - frameCountTolerance).rounded(.up)
    return nominalRate / max(divisor, 1)
}

/// Delays in the format's units. Each is the difference of two rounded cumulative times,
/// so rounding error never accumulates.
func quantisedDelays(frameCount: Int, fps: Double, timing: TimingModel) -> [Int] {
    let unitsPerFrame = Double(timing.unitsPerSecond) / fps
    return (0..<frameCount).map { index in
        let units = Int((Double(index + 1) * unitsPerFrame).rounded()) - Int((Double(index) * unitsPerFrame).rounded())
        return max(units, timing.minimumDelayUnits)
    }
}

public func plan(_ project: Project, source: SourceInfo, timing: TimingModel) throws(ValidationFailure) -> RenderPlan {
    let problems = validate(project, source: source, timing: timing)
    guard !problems.contains(where: { $0.severity == .error }) else {
        throw ValidationFailure(problems: problems)
    }
    let segments = normalizedSegments(of: project, in: source)
    let frames: [PlannedFrame]
    switch (project.fps, source.frameDurations) {
    case (.source, let durations?), (nil, let durations?):
        frames = sourceFrames(in: segments, frameDurations: durations, speed: project.speed, timing: timing)
    case (.fixed(let fps), _):
        frames = sampledFrames(in: segments, speed: project.speed, fps: fps, timing: timing)
    default:
        let fps = min(defaultFrameRate(forNominalRate: source.nominalFrameRate), timing.maximumFrameRate ?? .infinity)
        frames = sampledFrames(in: segments, speed: project.speed, fps: fps, timing: timing)
    }
    let whole = PixelRect(x: 0, y: 0, width: source.pixelSize.width, height: source.pixelSize.height)
    return RenderPlan(
        outputSize: outputSize(of: project, frame: frameSize(of: project, in: source)), crop: project.crop,
        zoom: project.zoom.isEmpty ? nil : PlannedZoom(frame: project.crop ?? whole, regions: project.zoom),
        captions: plannedCaptions(of: project), loopsForever: project.loop != .none,
        frames: project.loop == .palindrome ? palindrome(of: frames) : frames
    )
}

/// The frames followed by themselves in reverse, leaving out both ends so that neither is shown twice in a row.
private func palindrome(of frames: [PlannedFrame]) -> [PlannedFrame] {
    guard frames.count > 2 else { return frames }
    return frames + frames.dropFirst().dropLast().reversed()
}

/// One frame every `1 / fps` seconds of output, which is `speed / fps` seconds of edited time.
private func sampledFrames(in segments: [TimeRange], speed: Double, fps: Double, timing: TimingModel) -> [PlannedFrame] {
    let editedDuration = segments.reduce(0) { $0 + $1.duration.seconds }
    let frameCount = max(1, Int((editedDuration / speed * fps - frameCountTolerance).rounded(.up)))
    let delays = quantisedDelays(frameCount: frameCount, fps: fps, timing: timing)
    return (0..<frameCount).map { index in
        PlannedFrame(
            sourceTime: sourceTime(atEditedTime: Time(seconds: Double(index) / fps * speed), in: segments),
            delay: Time(seconds: Double(delays[index]) / Double(timing.unitsPerSecond))
        )
    }
}

/// One frame for each source frame displayed during a segment, for as long as it is displayed inside that segment, divided by the speed.
/// Delays are the differences of rounded running totals, so rounding error never accumulates.
private func sourceFrames(in segments: [TimeRange], frameDurations: [Time], speed: Double, timing: TimingModel) -> [PlannedFrame] {
    var frames: [PlannedFrame] = []
    var outputSeconds = 0.0
    var unitsSoFar = 0
    for segment in mergingTouching(segments) {
        var frameStart = 0.0
        for duration in frameDurations {
            let shown = TimeRange(
                start: max(Time(seconds: frameStart), segment.start),
                end: min(Time(seconds: frameStart + duration.seconds), segment.end)
            )
            frameStart += duration.seconds
            guard shown.duration.seconds > frameCountTolerance else { continue }
            outputSeconds += shown.duration.seconds / speed
            let unitsAtEnd = Int((outputSeconds * Double(timing.unitsPerSecond)).rounded())
            let units = max(unitsAtEnd - unitsSoFar, timing.minimumDelayUnits)
            unitsSoFar = unitsAtEnd
            frames.append(PlannedFrame(sourceTime: shown.start, delay: Time(seconds: Double(units) / Double(timing.unitsPerSecond))))
        }
    }
    return frames
}

/// Joins each segment to the one before it when the two touch, so a frame shown across the join stays one frame.
private func mergingTouching(_ segments: [TimeRange]) -> [TimeRange] {
    segments.reduce(into: []) { merged, segment in
        if let last = merged.last, last.end == segment.start {
            merged[merged.count - 1].end = segment.end
        } else {
            merged.append(segment)
        }
    }
}
