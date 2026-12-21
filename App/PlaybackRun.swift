// ABOUTME: One run of playback: at each refresh of the screen it puts the frame due then on show, and reads the next one ahead.
// ABOUTME: Which frame is due is Core's PlaybackSchedule; this holds the display link and the frame in hand.

import AppKit
import MutoCore

/// What a run of playback did, for seeing how smooth it was.
struct PlaybackStatistics: Equatable {
    /// The screen's refreshes each second.
    var refreshRate = 0.0
    /// How many frames stayed on show for each number of refreshes. Smooth playback has nearly all its frames at one number.
    var framesHeldForRefreshes: [Int: Int] = [:]
    /// Frames that were not read by the refresh they were due at, and went on show after it.
    var lateFrames = 0
}

@MainActor
final class PlaybackRun: NSObject {
    private let plan: RenderPlan
    private let schedule: PlaybackSchedule
    private let reader: any SequentialFrameReader
    /// Whether the reader is asked for a frame by its time in the output, as the encoded output is read, and not by its source time.
    private let readsOutputTime: Bool
    /// How many times the output's own speed the plan is played at.
    private let rate: Double
    /// The size to read frames at, which follows the window.
    var size: () -> PixelSize? = { nil }
    /// Puts a frame on show. The time is the source time of the frame shown before it, or nil where playback starts afresh.
    var show: (PlannedFrame, PreviewFrame, Time?) -> Void = { _, _, _ in }
    /// The frame to carry on from when the playhead has been moved since playback last put it somewhere.
    var movedTo: () -> Int? = { nil }
    var ended: () -> Void = {}
    private(set) var statistics = PlaybackStatistics()

    private var link: CADisplayLink?
    /// The frame playback is counted from, and the screen's time at which it came on. There is no time until that frame has been read:
    /// the first one takes longer than those after it, which would all be late if they were counted from before it.
    private var first: Int
    private var origin: Double?
    /// The frame due at the last refresh, and the frame on show.
    private var wanted: Int?
    private var shown: Int?
    /// The screen's time at the refresh the frame on show came on at, and at the last refresh.
    private var shownAt = 0.0
    private var refreshedAt = 0.0
    /// A frame read ahead of its time, and the frame being read.
    private var ready: (index: Int, image: PreviewFrame)?
    private var reading: Int?

    init(plan: RenderPlan, from first: Int, rate: Double = 1, reader: any SequentialFrameReader, readsOutputTime: Bool = false) {
        self.plan = plan
        schedule = PlaybackSchedule(plan)
        self.reader = reader
        self.readsOutputTime = readsOutputTime
        self.rate = rate
        self.first = first
    }

    /// Starts calling back at each refresh of the screen `view` is on.
    func start(in view: NSView) {
        link = view.displayLink(target: self, selector: #selector(refresh(_:)))
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func refresh(_ link: CADisplayLink) {
        if let moved = movedTo() {
            first = moved
            origin = nil
            wanted = nil
            shown = nil
            ready = nil
        }
        let interval = link.targetTimestamp - link.timestamp
        statistics.refreshRate = interval > 0 ? 1 / interval : 0
        refreshedAt = link.targetTimestamp
        guard let began = origin else {
            if reading == nil { read(first) }
            return
        }
        // A frame due between two refreshes goes on at the nearer one, so that frames of one length are not
        // shown for different numbers of refreshes by times that fall a hair to either side of a refresh.
        let elapsed = link.targetTimestamp - began + interval / 2
        guard let due = schedule.frame(from: first, after: elapsed * rate) else {
            ended()
            return
        }
        wanted = due
        if due != shown, let ready, ready.index == due { present(ready.index, ready.image) }
        // One frame is kept in hand: the one that follows the frame on show, or the frame due when that is not yet on show.
        // At a speed that passes frames over, that is the frame due at the next refresh.
        let next = schedule.frame(from: first, after: (elapsed + interval) * rate)
        let needed = due != shown ? due : next != nil && next != due ? next : schedule.frame(after: due)
        if let needed, ready?.index != needed, reading == nil { read(needed) }
    }

    private func read(_ index: Int) {
        guard let size = size() else { return }
        reading = index
        let time = readsOutputTime ? schedule.start(of: index) : plan.frames[index].sourceTime
        Task {
            let image = try? await PreviewFrame.of(reader.frame(at: time, size: size))
            guard link != nil else { return }
            reading = nil
            let isFirst = origin == nil
            // A first frame that cannot be read is passed over like any other.
            if index == first, isFirst { origin = refreshedAt }
            guard let image else { return }
            if isFirst {
                present(index, image)
                return
            }
            // A frame whose refresh has passed goes on show as soon as it is read.
            if wanted != shown {
                statistics.lateFrames += 1
                present(index, image)
            } else {
                ready = (index, image)
            }
        }
    }

    private func present(_ index: Int, _ image: PreviewFrame) {
        if shown != nil, statistics.refreshRate > 0 {
            let refreshes = Int(((refreshedAt - shownAt) * statistics.refreshRate).rounded())
            statistics.framesHeldForRefreshes[refreshes, default: 0] += 1
        }
        shownAt = refreshedAt
        // A frame that is not later than the one before it begins the plan again, or follows a move of the playhead.
        let previous = shown.flatMap { $0 < index ? plan.frames[$0].sourceTime : nil }
        shown = index
        ready = nil
        show(plan.frames[index], image, previous)
    }
}
