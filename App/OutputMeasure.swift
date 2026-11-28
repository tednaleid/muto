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
    /// The size of the export in bytes. It stays on show while a newer one is worked out.
    private(set) var bytes: Int?
    /// Whether `bytes` is the size of the encoded output, not an estimate.
    private(set) var isExact = false
    /// Whether `bytes` is for the project as it is now.
    private(set) var isCurrent = false
    /// The project being measured.
    private(set) var project: Project?
    /// The encoded output of `project`.
    private var encoded: Data?
    /// How much of the encoding is done, 0 to 1, while it runs.
    private(set) var encodingProgress: Double?
    /// Whether the encoded output is waited for. It is then made whatever its size.
    private var isAwaited = false
    private var estimation: Task<Void, Never>?
    private var encoding: Task<Void, Never>?
    /// How long the project must stay unchanged before it is measured.
    private static let delay = Duration.milliseconds(400)

    func reset() {
        estimation?.cancel()
        encoding?.cancel()
        bytes = nil
        isExact = false
        isCurrent = false
        project = nil
        encoded = nil
        encodingProgress = nil
        isAwaited = false
    }

    /// The encoded output, when it has been made for this project.
    func encodedOutput(of project: Project) -> Data? {
        project == self.project ? encoded : nil
    }

    /// The encoded output of this project, after waiting for an encoding of it that is still running.
    /// Nil when there is none: the project has changed, or its encoding was stopped or failed.
    func encodedOutputWhenReady(of project: Project) async -> Data? {
        guard project == self.project else { return nil }
        if encoded == nil, let encoding {
            isAwaited = true
            await encoding.value
        }
        return encodedOutput(of: project)
    }

    /// Estimates the export and encodes it, side by side. Whichever ends first is shown: the encoded output
    /// stops the estimate, and an estimate over the limit for encoding without being asked stops the encoding.
    func measure(_ project: Project, plan: RenderPlan?, renderer: any FrameRenderer) {
        estimation?.cancel()
        encoding?.cancel()
        self.project = project
        isCurrent = false
        encoded = nil
        encodingProgress = nil
        isAwaited = false
        guard let plan else { return }
        encoding = Task.detached(priority: .utility) { [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled else { return }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("muto-encode-\(UUID().uuidString).gif")
            defer { try? FileManager.default.removeItem(at: file) }
            let encoder = WholeFileEncoder(MutoGIFEncoder())
            let written: Void? = try? await export(plan, quality: project.quality, renderer: renderer, encoder: encoder, to: file) { done, total in
                Task { @MainActor in self?.show(progress: Double(done) / Double(total), of: project) }
            }
            guard written != nil, let data = try? Data(contentsOf: file) else { return }
            await self?.show(encoded: data, of: project)
        }
        // A plan of few frames is estimated by encoding it whole, which the encoding does already.
        guard isSampled(frameCount: forwardFrameCount(of: plan), sampling: .standard) else { return }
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

    /// A result that arrives after the project has changed again is dropped.
    private func show(estimate: Int?, of project: Project) {
        guard project == self.project, encoded == nil, let estimate else { return }
        bytes = estimate
        isExact = false
        isCurrent = true
        if !encodesInBackground(estimatedBytes: estimate), !isAwaited {
            encoding?.cancel()
            encodingProgress = nil
        }
    }

    /// A report can arrive after the encoding has ended; it must not bring the progress back.
    private func show(progress: Double, of project: Project) {
        guard project == self.project, encoded == nil, encoding?.isCancelled == false else { return }
        encodingProgress = progress
    }

    private func show(encoded data: Data, of project: Project) {
        guard project == self.project else { return }
        estimation?.cancel()
        encoded = data
        encodingProgress = nil
        bytes = data.count
        isExact = true
        isCurrent = true
    }
}
