// ABOUTME: One run of backward playback: it shows the frame due at each moment, rendering each one by its time.
// ABOUTME: A source decodes forward, so backward frames are sought one at a time, and a frame not rendered in time is passed over.

import AppKit
import MutoCore

@MainActor
final class BackwardRun {
    private let plan: RenderPlan
    private let schedule: PlaybackSchedule
    private let renderer: any FrameRenderer
    /// Whether the renderer is asked for a frame by its time in the output, as the encoded output is read, and not by its source time.
    private let readsOutputTime: Bool
    /// How many times the output's own speed the plan is played at.
    private let rate: Double
    private var first: Int
    private var task: Task<Void, Never>?
    /// The size to render frames at, which follows the window.
    var size: () -> PixelSize? = { nil }
    var show: (PlannedFrame, PreviewFrame) -> Void = { _, _ in }
    /// The frame to carry on from when the playhead has been moved since playback last put it somewhere.
    var movedTo: () -> Int? = { nil }
    var ended: () -> Void = {}

    /// How long to wait before asking again which frame is due, while the frame on show is still the one.
    private static let wait = Duration.milliseconds(4)

    init(plan: RenderPlan, from first: Int, rate: Double, renderer: any FrameRenderer, readsOutputTime: Bool = false) {
        self.plan = plan
        schedule = PlaybackSchedule(plan)
        self.renderer = renderer
        self.readsOutputTime = readsOutputTime
        self.rate = rate
        self.first = first
    }

    func start() {
        task = Task { await run() }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func run() async {
        let clock = ContinuousClock()
        var began = clock.now
        var shown: Int?
        while !Task.isCancelled {
            if let moved = movedTo() {
                first = moved
                began = clock.now
                shown = nil
            }
            let due = schedule.frame(from: first, back: (clock.now - began) / .seconds(1) * rate)
            // A plan that has reached its start ends on its first frame.
            let index = due ?? 0
            if index != shown, let image = await image(of: index) {
                guard !Task.isCancelled else { return }
                shown = index
                show(plan.frames[index], image)
            } else if due != nil {
                try? await Task.sleep(for: Self.wait)
            }
            if due == nil {
                ended()
                return
            }
        }
    }

    private func image(of index: Int) async -> PreviewFrame? {
        guard let size = size() else { return nil }
        let time = readsOutputTime ? schedule.start(of: index) : plan.frames[index].sourceTime
        return try? await PreviewFrame.of(renderer.frame(at: time, size: size))
    }
}
