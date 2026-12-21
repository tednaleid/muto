// ABOUTME: Magnifies the timeline and the tracks over it, all alike, while the drag of an edge holds still.
// ABOUTME: Also the drag of a bar on a track, which the caption and zoom tracks have in common.

import Foundation
import MutoCore
import Observation

@MainActor
@Observable
final class TimelineMagnifier {
    /// The magnified layout, until the drag ends. Its segments are those at the time it was made.
    private(set) var magnified: TimelineLayout?
    @ObservationIgnored private var pause: Timer?

    static let inset = 12.0
    private static let pauseBeforeMagnifying = 0.5
    /// The width of one source frame in the magnified timeline.
    private static let frameWidth = 8.0

    /// The layout to draw with: the whole source across `width`, or a part of it magnified.
    func layout(_ segments: [TimeRange], duration: Time, width: Double) -> TimelineLayout {
        guard var magnified else { return .fitting(segments, duration: duration, width: width, inset: Self.inset) }
        magnified.segments = segments
        return magnified
    }

    /// Starts the wait again; when the pointer has held still for the whole of it, `layout` is magnified around the time `edge` gives,
    /// which stays where it is drawn. `then` is called with that time, for the drag to be counted from.
    func magnifyAfterPause(
        frameRate: Double, layout: @escaping @MainActor () -> TimelineLayout, edge: @escaping @MainActor () -> Time?,
        then: @escaping @MainActor (Time) -> Void
    ) {
        pause?.invalidate()
        guard magnified == nil else { return }
        let timer = Timer(timeInterval: Self.pauseBeforeMagnifying, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let time = edge() else { return }
                let (layout, scale) = (layout(), Self.frameWidth * frameRate)
                guard scale > layout.pointsPerSecond else { return }
                self.magnified = layout.zoomed(to: scale, keeping: time, atX: layout.x(for: time))
                then(time)
            }
        }
        // The pointer is tracked in a run loop mode of its own, so the default mode would not fire until release.
        RunLoop.main.add(timer, forMode: .common)
        pause = timer
    }

    func dragEnded() {
        pause?.invalidate()
        magnified = nil
    }
}

/// The drag of a bar on a track, from mouse down to mouse up.
struct BarDrag {
    /// How near an end of a bar the pointer takes hold of that end.
    static let endReach = 5.0

    let target: TrackBars.Target
    /// The time of the part that is held, when the pointer was at `downX`.
    private var from: Time
    private var downX: Double
    private var x: Double

    init(_ target: TrackBars.Target, of range: TimeRange, atX x: Double) {
        self.target = target
        from = Self.time(of: target.part, in: range)
        downX = x
        self.x = x
    }

    static func time(of part: TrackBars.Part, in range: TimeRange) -> Time {
        part == .edge(.end) ? range.end : range.start
    }

    /// The time the part that is held reaches with the pointer at `x`.
    mutating func move(toX x: Double, in layout: TimelineLayout) -> Time {
        self.x = x
        return layout.time(from, movedBy: x - downX)
    }

    /// Counts the drag from where the pointer is, with the part that is held at `time`.
    mutating func restart(at time: Time) {
        from = time
        downX = x
    }
}

extension AppModel {
    var sourceFrameRate: Double {
        guard let rate = source?.renderer.info.nominalFrameRate, rate > 0 else { return 25 }
        return rate
    }
}
