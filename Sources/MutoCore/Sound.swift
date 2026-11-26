// ABOUTME: The rule that keeps a source's sound in step with the frames played in the preview.
// ABOUTME: Sound is for the preview only: nothing about it is in a project, a plan or an export.

/// What is heard of the source's sound.
public enum HeardSound: Equatable, Sendable {
    case silent
    /// Sound has been started and its time is not yet known.
    case starting
    /// The source time being heard.
    case at(Time)
}

public enum SoundCue: Equatable, Sendable {
    case silent
    /// Play from this source time.
    case start(Time)
    case carryOn
}

/// How far sound may be from the picture before it is started again, in seconds of the output.
public let soundDriftAllowed = 0.08

/// What the sound does as the frame for `current` is shown after the frame for `previous`, both source times.
/// `previous` is nil for the first frame played and for the first of each loop. Frames that run backward are silent.
/// Sound further from the frame than the drift allowed plus one source frame starts again at the frame, which is also how it crosses a cut.
public func soundCue(previous: Time?, current: Time, heard: HeardSound, speed: Double, sourceFrame: Double) -> SoundCue {
    if let previous, current < previous { return .silent }
    switch heard {
    case .silent: return .start(current)
    case .starting: return .carryOn
    case .at(let time):
        return abs(time.seconds - current.seconds) > soundDriftAllowed * speed + sourceFrame ? .start(current) : .carryOn
    }
}
