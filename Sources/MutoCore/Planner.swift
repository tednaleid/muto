// ABOUTME: The planner: turns a project and the facts about its source into a render plan.
// ABOUTME: A pure function, and the only place where sampling and delay rounding happen.

/// Frame rates at or below this need no reduction by default.
private let defaultFrameRateCeiling = 30.0
private let fallbackFrameRate = 25.0
/// Absorbs floating-point error when a duration is a whole number of frames.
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
    let editedDuration = segments.reduce(0) { $0 + $1.duration.seconds }
    let fps = project.fps ?? min(defaultFrameRate(forNominalRate: source.nominalFrameRate), timing.maximumFrameRate ?? .infinity)
    let frameCount = max(1, Int((editedDuration * fps - frameCountTolerance).rounded(.up)))
    let delays = quantisedDelays(frameCount: frameCount, fps: fps, timing: timing)
    let frames = (0..<frameCount).map { index in
        PlannedFrame(
            sourceTime: sourceTime(atEditedTime: Time(seconds: Double(index) / fps), in: segments),
            delay: Time(seconds: Double(delays[index]) / Double(timing.unitsPerSecond))
        )
    }
    return RenderPlan(outputSize: source.pixelSize, loopsForever: project.loop == .forever, frames: frames)
}
