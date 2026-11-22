// ABOUTME: The size estimate: encodes a few runs of planned frames and scales their sizes up to the whole plan.
// ABOUTME: Choosing the runs and the arithmetic are pure functions; the sampling goes through the renderer and encoder ports.

import Foundation

/// How much of a plan is encoded to estimate its size.
public struct SizeSampling: Equatable, Sendable {
    public var runs: Int
    /// Frames in each run. They are consecutive, so every frame after the first costs what it does in the real file.
    public var runLength: Int

    public init(runs: Int, runLength: Int) {
        self.runs = runs
        self.runLength = runLength
    }

    public static let standard = SizeSampling(runs: 3, runLength: 5)
}

/// What one run of frames came to when encoded.
public struct SizeSample: Equatable, Sendable {
    public var frameCount: Int
    /// The run as a file of its own.
    public var bytes: Int
    /// The run's first frame as a file of its own. An encoder stores a first frame whole and later frames as changes.
    public var firstFrameBytes: Int

    public init(frameCount: Int, bytes: Int, firstFrameBytes: Int) {
        self.frameCount = frameCount
        self.bytes = bytes
        self.firstFrameBytes = firstFrameBytes
    }
}

/// The frames to encode, as ranges of positions in a plan of `frameCount` frames.
public func sampleRuns(frameCount: Int, sampling: SizeSampling) -> [Range<Int>] {
    guard frameCount > 0 else { return [] }
    guard sampling.runs > 0, sampling.runLength > 0, frameCount > sampling.runs * sampling.runLength else { return [0..<frameCount] }
    return (0..<sampling.runs).map { run in
        let middle = (Double(run) + 0.5) * Double(frameCount) / Double(sampling.runs)
        let start = Int(middle - Double(sampling.runLength) / 2)
        return start..<start + sampling.runLength
    }
}

/// The size of a file of `frameCount` frames: one first frame, and the mean later frame for each frame after it.
public func estimatedBytes(from samples: [SizeSample], frameCount: Int) -> Int {
    guard !samples.isEmpty, frameCount > 0 else { return 0 }
    let firstFrame = Double(samples.reduce(0) { $0 + $1.firstFrameBytes }) / Double(samples.count)
    let laterFrames = samples.reduce(0) { $0 + $1.frameCount - 1 }
    let laterBytes = samples.reduce(0) { $0 + $1.bytes - $1.firstFrameBytes }
    let perLaterFrame = laterFrames > 0 ? Double(laterBytes) / Double(laterFrames) : 0
    return Int((firstFrame + perLaterFrame * Double(frameCount - 1)).rounded())
}

/// Estimates the size of the file `plan` would export to. Files are written to `scratch` and removed again.
public func estimateSize(
    of plan: RenderPlan,
    quality: Int,
    renderer: any FrameRenderer,
    encoder: any Encoder,
    scratch: URL,
    sampling: SizeSampling = .standard
) async throws -> Int {
    var samples: [SizeSample] = []
    for run in sampleRuns(frameCount: plan.frames.count, sampling: sampling) {
        let files = (run: scratch.appendingPathComponent(UUID().uuidString), first: scratch.appendingPathComponent(UUID().uuidString))
        defer {
            try? FileManager.default.removeItem(at: files.run)
            try? FileManager.default.removeItem(at: files.first)
        }
        func settings(frameCount: Int) -> EncodeSettings {
            EncodeSettings(size: plan.outputSize, frameCount: frameCount, loopsForever: plan.loopsForever, quality: quality)
        }
        var whole = try encoder.makeSession(settings: settings(frameCount: run.count), output: files.run)
        for index in run {
            try Task.checkCancellation()
            let planned = plan.frames[index]
            let frame = try await renderer.frame(at: planned.sourceTime, size: plan.outputSize)
            try whole.append(frame, delay: planned.delay)
            if index == run.lowerBound {
                var alone = try encoder.makeSession(settings: settings(frameCount: 1), output: files.first)
                try alone.append(frame, delay: planned.delay)
                try alone.finish()
            }
        }
        try whole.finish()
        samples.append(SizeSample(frameCount: run.count, bytes: try byteCount(of: files.run), firstFrameBytes: try byteCount(of: files.first)))
    }
    return estimatedBytes(from: samples, frameCount: plan.frames.count)
}

private func byteCount(of file: URL) throws -> Int {
    try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
}
