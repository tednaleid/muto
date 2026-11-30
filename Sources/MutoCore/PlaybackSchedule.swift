// ABOUTME: Which of a plan's frames is on show at each moment of playback, for a player that asks at each refresh of the screen.
// ABOUTME: Also the timing playback plans with: a format's frames, with delays that are not rounded to the format's units.

extension TimingModel {
    /// This format's timing for playing a plan back: the same frames, with delays as fine as a microsecond.
    /// A format's own units can make equal frames unequal, as GIF's centiseconds make 30 frames a second
    /// a mix of 3 and 4, and a screen shows that as judder.
    public var playback: TimingModel {
        let finer = 1_000_000 / unitsPerSecond
        return TimingModel(unitsPerSecond: unitsPerSecond * finer, minimumDelayUnits: minimumDelayUnits * finer, maximumFrameRate: maximumFrameRate)
    }
}

public struct PlaybackSchedule: Sendable {
    /// When each frame comes on, in seconds from the first frame's start.
    private let starts: [Double]
    private let duration: Double
    private let loops: Bool

    /// A time this close before a frame's start shows that frame. Starts are sums of delays, which are not exact.
    private static let tolerance = 0.000_001

    public init(_ plan: RenderPlan) {
        var starts: [Double] = []
        var total = 0.0
        for frame in plan.frames {
            starts.append(total)
            total += frame.delay.seconds
        }
        self.starts = starts
        duration = total
        loops = plan.loopsForever
    }

    /// The frame on show `seconds` after frame `first` came on. Nil when playback has ended, which a plan that loops never does.
    public func frame(from first: Int, after seconds: Double) -> Int? {
        guard starts.indices.contains(first), duration > 0 else { return nil }
        var time = starts[first] + seconds + Self.tolerance
        if time >= duration {
            guard loops else { return nil }
            time = time.truncatingRemainder(dividingBy: duration)
        }
        return frame(at: time)
    }

    /// The frame on show `seconds` before frame `first` came on, as a plan played backward shows it.
    /// Nil before the plan's start, which a plan that loops goes on from its end.
    public func frame(from first: Int, back seconds: Double) -> Int? {
        guard starts.indices.contains(first), duration > 0 else { return nil }
        var time = starts[first] - seconds + Self.tolerance
        if time < 0 {
            guard loops else { return nil }
            time = time.truncatingRemainder(dividingBy: duration) + duration
        }
        return frame(at: time)
    }

    /// The last frame that starts at or before `time`.
    private func frame(at time: Double) -> Int {
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= time { low = middle } else { high = middle - 1 }
        }
        return low
    }

    /// When frame `index` comes on, counted from the first frame's start: its place in the output's own time.
    public func start(of index: Int) -> Time {
        Time(seconds: starts[index])
    }

    /// The frame that follows `index`: the next, or the first after the last of a plan that loops. Nil at the end of one that does not.
    public func frame(after index: Int) -> Int? {
        if index + 1 < starts.count { return index + 1 }
        return loops && !starts.isEmpty ? 0 : nil
    }
}
