// ABOUTME: Works out the size of the export: an estimate, and the encoded output itself when that is quick enough to make.
// ABOUTME: Both start once the project has stopped changing for a moment, and a change to the project cancels them.

import Foundation
import MutoAdapters
import MutoCore
import MutoGIF
import Observation

@MainActor
@Observable
final class OutputMeasure {
    /// The size of the export in bytes. While a newer one is worked out, it is the last one scaled by what the edit did
    /// to the number of frames and their size.
    private(set) var bytes: Int?
    /// Whether `bytes` is the size of the encoded output, not an estimate.
    private(set) var isExact = false
    /// Whether `bytes` is for the project as it is now.
    private(set) var isCurrent = false
    /// The project being measured.
    private(set) var project: Project?
    /// The encoded output of `project`.
    private var encoded: Data?
    /// How much of the encoding is done, 0 to 1, from when it is asked for until it ends or is stopped.
    private(set) var encodingProgress: Double?
    /// Whether the estimate is being worked out.
    private(set) var isEstimating = false
    /// Called when the encoded output of `project` has been made.
    var onEncoded: () -> Void = {}
    /// Whether the encoded output is required. It is then made whatever its size.
    private var isRequired = false
    /// What the encoding is made from.
    private var plan: RenderPlan?
    private var renderer: (any FrameRenderer)?
    private var estimation: Task<Void, Never>?
    private var encoding: Task<Void, Never>?
    /// Counts the encodings started, so that a report from an earlier one is told from the running one's.
    private var encodingRun = 0
    /// How long the project must stay unchanged before it is measured.
    static let delay = Duration.milliseconds(400)

    func reset() {
        estimation?.cancel()
        encoding?.cancel()
        bytes = nil
        isExact = false
        isCurrent = false
        project = nil
        plan = nil
        renderer = nil
        encoded = nil
        encodingProgress = nil
        isEstimating = false
        isRequired = false
    }

    /// The encoded output, when it has been made for this project.
    func encodedOutput(of project: Project) -> Data? {
        project == self.project ? encoded : nil
    }

    /// The encoded output of this project, after waiting for its encoding.
    /// Nil when there is none: the project has changed, or its encoding failed.
    func encodedOutputWhenReady(of project: Project) async -> Data? {
        guard project == self.project else { return nil }
        requireEncoded(after: .zero)
        if encoded == nil { await encoding?.value }
        return encodedOutput(of: project)
    }

    /// Asks for the encoded output whatever its size: an encoding that is running is not stopped by the estimate,
    /// and one that was stopped starts again after `delay`.
    func requireEncoded(after delay: Duration) {
        isRequired = true
        guard encoded == nil, encodingProgress == nil, let project, let plan, let renderer else { return }
        encode(plan, of: project, renderer: renderer, after: delay)
    }

    /// Takes back the asking. An encoding that only the asking kept running is stopped, and an output that only
    /// the asking had made is let go.
    func withdrawRequirement() {
        isRequired = false
        // While the estimate is worked out, its arrival decides.
        guard let bytes, isCurrent, !encodesInBackground(estimatedBytes: bytes) else { return }
        encoding?.cancel()
        encodingProgress = nil
        encoded = nil
    }

    /// Estimates the export and encodes it, side by side. Whichever ends first is shown: the encoded output
    /// stops the estimate, and an estimate over the limit for encoding without being asked stops the encoding.
    /// An output that is very likely over that limit is not encoded until its estimate says it is within it.
    func measure(_ project: Project, plan: RenderPlan?, renderer: any FrameRenderer) {
        estimation?.cancel()
        encoding?.cancel()
        self.project = project
        if let bytes, let old = self.plan, let plan { self.bytes = rescaledBytes(bytes, from: old, to: plan) }
        self.plan = plan
        self.renderer = renderer
        isExact = false
        isCurrent = false
        encoded = nil
        encodingProgress = nil
        isEstimating = false
        isRequired = false
        guard let plan else { return }
        // A plan of few frames is estimated by encoding it whole, which the encoding does already.
        let isSampled = isSampled(frameCount: forwardFrameCount(of: plan), sampling: .standard)
        // The likely size: the last one, scaled by what the edit did, or failing that a rough one from the frames and pixels.
        if !isSampled || encodesInBackground(estimatedBytes: bytes ?? roughBytes(of: plan)) {
            encode(plan, of: project, renderer: renderer, after: Self.delay)
        }
        guard isSampled else { return }
        isEstimating = true
        estimation = Task.detached(priority: .utility) { [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled else { return }
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("muto-estimate-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: scratch) }
            let bytes = try? await estimateSize(
                of: plan, quality: project.quality, renderer: renderer, encoder: MutoGIFEncoder(), scratch: scratch
            )
            await self?.show(estimate: bytes, of: project)
        }
    }

    private func encode(_ plan: RenderPlan, of project: Project, renderer: any FrameRenderer, after delay: Duration) {
        encodingRun += 1
        let run = encodingRun
        encodingProgress = 0
        encoding = Task.detached(priority: .utility) { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("muto-encode-\(UUID().uuidString).gif")
            defer { try? FileManager.default.removeItem(at: file) }
            let encoder = WholeFileEncoder(MutoGIFEncoder())
            let written: Void? = try? await export(plan, quality: project.quality, renderer: renderer, encoder: encoder, to: file) { done, total in
                Task { @MainActor in self?.show(progress: Double(done) / Double(total), ofRun: run) }
            }
            let data = written == nil ? nil : try? Data(contentsOf: file)
            await self?.show(encoded: data, ofRun: run)
        }
    }

    /// A result that arrives after the project has changed again is dropped.
    private func show(estimate: Int?, of project: Project) {
        guard project == self.project, encoded == nil else { return }
        isEstimating = false
        guard let estimate else { return }
        bytes = estimate
        isExact = false
        isCurrent = true
        if encodesInBackground(estimatedBytes: estimate) {
            if encodingProgress == nil, let plan, let renderer { encode(plan, of: project, renderer: renderer, after: .zero) }
        } else if !isRequired {
            encoding?.cancel()
            encodingProgress = nil
        }
    }

    /// A report can arrive after the encoding has ended or been stopped; it must not bring the progress back.
    private func show(progress: Double, ofRun run: Int) {
        guard run == encodingRun, encodingProgress != nil else { return }
        encodingProgress = progress
    }

    /// The end of an encoding that was not stopped: its output, or nil when it failed.
    private func show(encoded data: Data?, ofRun run: Int) {
        guard run == encodingRun, encodingProgress != nil else { return }
        encodingProgress = nil
        guard let data else { return }
        estimation?.cancel()
        isEstimating = false
        encoded = data
        bytes = data.count
        isExact = true
        isCurrent = true
        onEncoded()
    }
}
