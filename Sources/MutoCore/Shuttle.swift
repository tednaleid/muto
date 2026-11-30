// ABOUTME: The shuttle keys: what pressing backward, pause or forward makes of the speed playback has.
// ABOUTME: A speed is a multiple of the output's own, negative when the plan is played backward and 0 when it is paused.

public enum ShuttleKey: Sendable {
    case backward
    case pause
    case forward
}

/// The fastest the shuttle keys play, as a multiple of the output's own speed.
public let fastestShuttleRate = 4.0

/// The speed of playback after `key` is pressed while it runs at `rate`. A press in the direction of travel doubles the speed,
/// and a press in the other direction starts that way at the output's own speed. Pause stops playback, and starts it forward when nothing plays.
public func shuttleRate(from rate: Double, pressing key: ShuttleKey) -> Double {
    switch key {
    case .pause: rate == 0 ? 1 : 0
    case .forward: rate > 0 ? min(rate * 2, fastestShuttleRate) : 1
    case .backward: rate < 0 ? max(rate * 2, -fastestShuttleRate) : -1
    }
}
