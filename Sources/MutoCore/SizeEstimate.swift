// ABOUTME: The size estimate: encodes the whole plan small as a profile, and a few runs of frames at full size to scale it up.
// ABOUTME: Choosing the frames and the arithmetic are pure functions; the measuring goes through the renderer and encoder ports.

import Foundation

/// How much of a plan is encoded to estimate its size.
public struct SizeSampling: Equatable, Sendable {
    /// Runs of consecutive frames encoded at full size.
    public var runs: Int
    /// Frames at the start of each run that are encoded and not measured. The first frames of a file cost less than they do later in it.
    public var warmUp: Int
    /// Frames measured in each run, after the warm-up.
    public var measured: Int
    /// Each side of the output is divided by this for the profile.
    public var profileDivisor: Int
    /// The profile's longer side is not divided to less than this many pixels. A smaller profile loses the small changes of text.
    public var profileFloor: Int
    /// The most frames the profile is made of. A plan with more is profiled in chunks, so that the estimate of a long plan
    /// takes no longer than that of a plan of this many frames.
    public var profileFrameLimit: Int
    /// The consecutive frames in each chunk of a profile made of chunks.
    public var profileChunk: Int

    public init(
        runs: Int, warmUp: Int, measured: Int, profileDivisor: Int, profileFloor: Int, profileFrameLimit: Int = .max, profileChunk: Int = 30
    ) {
        self.runs = runs
        self.warmUp = warmUp
        self.measured = measured
        self.profileDivisor = profileDivisor
        self.profileFloor = profileFloor
        self.profileFrameLimit = profileFrameLimit
        self.profileChunk = profileChunk
    }

    public var runLength: Int { warmUp + measured }

    public static let standard = SizeSampling(
        runs: 5, warmUp: 2, measured: 3, profileDivisor: 4, profileFloor: 240, profileFrameLimit: 1500, profileChunk: 30
    )
}

/// What the encoded files came to, in bytes.
public struct SizeMeasurement: Equatable, Sendable {
    /// The plan's first frame at full size, as a file of its own. An encoder stores a first frame whole and later frames as changes.
    public var firstFrameBytes = 0
    /// The profile: the plan's forward frames, encoded small as one file.
    public var profileBytes = 0
    /// The first frame at the profile's size, as a file of its own.
    public var profileFirstFrameBytes = 0
    public var profileFrameCount = 0
    public var runs: [RunMeasurement] = []

    public init() {}
}

/// A run of frames to encode at full size, and the number of equal shares of the profile's cost it stands for.
public struct SampleRun: Equatable, Sendable {
    public var frames: Range<Int>
    public var shares: Int

    public init(frames: Range<Int>, shares: Int) {
        self.frames = frames
        self.shares = shares
    }
}

/// What the measured frames of one run came to, at full size and at the profile's size.
public struct RunMeasurement: Equatable, Sendable {
    public var frameCount: Int
    public var bytes: Int
    public var profileBytes: Int
    public var shares: Int

    public init(frameCount: Int, bytes: Int, profileBytes: Int, shares: Int) {
        self.frameCount = frameCount
        self.bytes = bytes
        self.profileBytes = profileBytes
        self.shares = shares
    }
}

/// False when the frames are so few that encoding them all costs little more than sampling them.
public func isSampled(frameCount: Int, sampling: SizeSampling) -> Bool {
    sampling.runs > 0 && sampling.runLength > 0 && frameCount > 2 * sampling.runs * sampling.runLength
}

/// The runs to encode at full size, as ranges of positions among the frames whose costs in the profile are given.
/// The cost of the frames after the first is cut into equal shares, one for each run, and a run has its measured frames
/// around the frame at the middle of its share. Costs of zero throughout spread the runs evenly.
/// One run stands for every share whose middle is among its measured frames, and runs may overlap.
public func sampleRuns(frameCosts: [Int], sampling: SizeSampling) -> [SampleRun] {
    let count = frameCosts.count
    guard count >= sampling.runLength else { return [] }
    let total = frameCosts.dropFirst().reduce(0, +)
    var runs: [SampleRun] = []
    var index = 1
    var costBefore = 0
    for run in 0..<sampling.runs {
        let share = (Double(run) + 0.5) / Double(sampling.runs)
        if total > 0 {
            while index < count - 1, Double(costBefore + frameCosts[index]) < share * Double(total) {
                costBefore += frameCosts[index]
                index += 1
            }
        } else {
            index = Int(share * Double(count))
        }
        if let last = runs.last, last.frames.dropFirst(sampling.warmUp).contains(index) {
            runs[runs.count - 1].shares += 1
        } else {
            let start = min(max(index - sampling.warmUp - sampling.measured / 2, 0), count - sampling.runLength)
            runs.append(SampleRun(frames: start..<start + sampling.runLength, shares: 1))
        }
    }
    return runs
}

/// The frames the profile is made of, among `frameCount` forward frames: all of them, or for more than the profile's limit,
/// chunks of consecutive frames at even spacing from the first frame to the last.
public func profileChunks(frameCount: Int, sampling: SizeSampling) -> [Range<Int>] {
    let chunk = max(sampling.profileChunk, sampling.runLength)
    let count = sampling.profileFrameLimit / max(chunk, 1)
    guard frameCount > sampling.profileFrameLimit, count > 1 else { return [0..<frameCount] }
    return (0..<count).map { index in
        let start = index * (frameCount - chunk) / (count - 1)
        return start..<start + chunk
    }
}

/// The runs to encode at full size, as ranges of the plan's frames, for a profile made of `chunks`, which are all of one length.
/// `frameCosts` has a cost for each frame of each chunk in turn. A chunk's first frames carry the cost of the jump
/// from the chunk before, which is no frame's cost in the output, so they place nothing. A run stays within its chunk.
public func sampleRuns(frameCosts: [Int], chunks: [Range<Int>], sampling: SizeSampling) -> [SampleRun] {
    guard chunks.count > 1, let length = chunks.first?.count, length >= sampling.runLength else {
        return sampleRuns(frameCosts: frameCosts, sampling: sampling)
    }
    var costs = frameCosts
    for index in costs.indices where index % length < sampling.warmUp { costs[index] = 0 }
    return sampleRuns(frameCosts: costs, sampling: sampling).map { run in
        let middle = run.frames.lowerBound + sampling.warmUp + sampling.measured / 2
        let chunk = min(middle / length, chunks.count - 1)
        let offset = min(max(run.frames.lowerBound - chunk * length, 0), length - sampling.runLength)
        let start = chunks[chunk].lowerBound + offset
        return SampleRun(frames: start..<start + sampling.runLength, shares: run.shares)
    }
}

/// The number of frames before the plan's source time first goes back. A palindrome's frames after these show the same pictures again.
public func forwardFrameCount(of plan: RenderPlan) -> Int {
    let turn = plan.frames.indices.dropFirst().first { plan.frames[$0].sourceTime < plan.frames[$0 - 1].sourceTime }
    return turn ?? plan.frames.count
}

public func profileSize(of outputSize: PixelSize, sampling: SizeSampling) -> PixelSize {
    let longest = max(outputSize.width, outputSize.height)
    return outputSize.scaled(toFit: max(longest / max(sampling.profileDivisor, 1), sampling.profileFloor))
}

/// The size of a file of `frameCount` frames: the first frame as measured, and the profile's later frames
/// scaled by what a frame costs at full size for each byte it costs in the profile. Each run gives that scale
/// for the shares of the profile it stands for.
public func estimatedBytes(from measurement: SizeMeasurement, frameCount: Int) -> Int {
    guard frameCount > 1 else { return measurement.firstFrameBytes }
    let laterFrames = Double(frameCount - 1)
    let scaled = measurement.runs.filter { $0.profileBytes > 0 }
    guard !scaled.isEmpty, measurement.profileFrameCount > 1 else {
        let frames = measurement.runs.reduce(0) { $0 + $1.frameCount }
        let perFrame = frames > 0 ? Double(measurement.runs.reduce(0) { $0 + $1.bytes }) / Double(frames) : 0
        return measurement.firstFrameBytes + Int((perFrame * laterFrames).rounded())
    }
    let profileLater = Double(measurement.profileBytes - measurement.profileFirstFrameBytes)
    let perProfileFrame = profileLater / Double(measurement.profileFrameCount - 1)
    let scale = scaled.reduce(0) { $0 + Double($1.shares) * Double($1.bytes) / Double($1.profileBytes) }
        / Double(scaled.reduce(0) { $0 + $1.shares })
    return measurement.firstFrameBytes + Int((perProfileFrame * laterFrames * scale).rounded())
}

/// A first guess at the size of an edited output, to show until it has been measured: the size before the edit,
/// scaled by the number of frames and the pixels in each. An edit that changes neither, as a change of quality does, leaves it as it was.
public func rescaledBytes(_ bytes: Int, from old: RenderPlan, to new: RenderPlan) -> Int {
    let before = Double(old.frames.count) * Double(old.outputSize.pixelCount)
    guard before > 0 else { return bytes }
    return Int((Double(bytes) * Double(new.frames.count) * Double(new.outputSize.pixelCount) / before).rounded())
}

/// What a pixel of one frame comes to in the output of a quiet clip, such as a talk in front of slides. Busier clips come to several times as much.
public let quietBytesPerPixel = 0.05

/// A size from the plan's frames and pixels alone, before anything is measured. It is at the low end of what outputs come to,
/// so a plan whose rough size is over a limit is very likely over it.
public func roughBytes(of plan: RenderPlan) -> Int {
    Int(Double(plan.frames.count) * Double(plan.outputSize.pixelCount) * quietBytesPerPixel)
}

/// The largest estimated output, in bytes, that is encoded in full without being asked.
/// Encoding takes about a second for each 5 MB, and the encoded output is held in memory.
public let backgroundEncodeLimit = 50_000_000

public func encodesInBackground(estimatedBytes: Int) -> Bool {
    estimatedBytes <= backgroundEncodeLimit
}

/// Estimates the size of the file `plan` would export to. Files are written to `scratch` and removed again.
/// A plan with few frames is encoded whole, so its estimate is the file's own size. A plan with more frames than
/// the profile's limit is profiled in chunks, and its frames between the chunks are not read.
public func estimateSize(
    of plan: RenderPlan,
    quality: Int,
    renderer: any FrameRenderer,
    encoder: any Encoder,
    scratch: URL,
    sampling: SizeSampling = .standard
) async throws -> Int {
    let measurer = Measurer(plan: plan, quality: quality, encoder: encoder, scratch: scratch)
    let renderer = renderer.composed(for: plan)
    let forward = forwardFrameCount(of: plan)
    let fullSize = renderer.makeSequentialReader()
    guard isSampled(frameCount: forward, sampling: sampling) else {
        return try await measurer.encode(Array(plan.frames.indices), size: plan.outputSize) { index in
            try await fullSize.frame(at: plan.frames[index].sourceTime, size: plan.outputSize)
        }.bytes
    }

    // The profile: the forward frames, small. Every one of them, or chunks of them for a long plan.
    let small = profileSize(of: plan.outputSize, sampling: sampling)
    let chunks = profileChunks(frameCount: forward, sampling: sampling)
    let profileReader = renderer.makeSequentialReader()
    var firstSmall: PixelBuffer?
    let profile = try await measurer.encode(chunks.flatMap { Array($0) }, size: small) { index in
        let frame = try await profileReader.frame(at: plan.frames[index].sourceTime, size: small)
        if index == 0 { firstSmall = frame }
        return frame
    }
    var measurement = SizeMeasurement()
    measurement.profileFrameCount = forward
    measurement.profileBytes = profile.bytes

    let first = try await fullSize.frame(at: plan.frames[0].sourceTime, size: plan.outputSize)
    measurement.firstFrameBytes = try await measurer.encode([0], size: plan.outputSize) { _ in first }.bytes
    measurement.profileFirstFrameBytes = try await measurer.encode([0], size: small) { _ in firstSmall }.bytes
    if chunks.count > 1, let length = chunks.first?.count {
        // A later frame of the profile costs the mean of the chunks' frames, less each chunk's first ones:
        // those carry the cost of the jump from the chunk before, which is no frame's cost in the output.
        let later = profile.frameCosts.indices.filter { $0 % length >= sampling.warmUp }
        let laterBytes = later.reduce(0) { $0 + profile.frameCosts[$1] }
        if laterBytes > 0 {
            measurement.profileFrameCount = later.count + 1
            measurement.profileBytes = measurement.profileFirstFrameBytes + laterBytes
        } else {
            // An encoder that cannot tell what each frame cost: every frame of the chunks is counted, jumps and all.
            measurement.profileFrameCount = profile.frameCosts.count
        }
    }
    for run in sampleRuns(frameCosts: profile.frameCosts, chunks: chunks, sampling: sampling) {
        measurement.runs.append(RunMeasurement(
            frameCount: run.frames.count - sampling.warmUp,
            bytes: try await measurer.measuredBytes(of: run.frames, warmUp: sampling.warmUp, size: plan.outputSize, reader: fullSize),
            profileBytes: try await measurer.measuredBytes(of: run.frames, warmUp: sampling.warmUp, size: small, reader: profileReader),
            shares: run.shares
        ))
    }
    return estimatedBytes(from: measurement, frameCount: plan.frames.count)
}

private struct MissingFrame: Error {}

/// Encodes frames of a plan to files in a scratch directory and reports their sizes.
private struct Measurer {
    let plan: RenderPlan
    let quality: Int
    let encoder: any Encoder
    let scratch: URL

    struct Encoded {
        /// The size of the file.
        var bytes: Int
        /// What the file grew by as each frame was given to the encoder. All zero for an encoder that cannot tell.
        var frameCosts: [Int]
    }

    /// Encodes the frames at `indices` as one file, each with its planned delay.
    func encode(_ indices: [Int], size: PixelSize, frame: (Int) async throws -> PixelBuffer?) async throws -> Encoded {
        let file = scratch.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let settings = EncodeSettings(size: size, frameCount: indices.count, loopsForever: plan.loopsForever, quality: quality)
        var session = try encoder.makeSession(settings: settings, output: file)
        var frameCosts: [Int] = []
        for index in indices {
            try Task.checkCancellation()
            guard let pixels = try await frame(index) else { throw MissingFrame() }
            let before = session.bytesWritten
            try session.append(pixels, delay: plan.frames[index].delay)
            frameCosts.append(session.bytesWritten - before)
        }
        try session.finish()
        return Encoded(bytes: try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0, frameCosts: frameCosts)
    }

    /// What the frames of a run after its warm-up add to a file: the run's size less the size of its warm-up alone.
    func measuredBytes(of run: Range<Int>, warmUp: Int, size: PixelSize, reader: any SequentialFrameReader) async throws -> Int {
        var frames: [Int: PixelBuffer] = [:]
        for index in run {
            try Task.checkCancellation()
            frames[index] = try await reader.frame(at: plan.frames[index].sourceTime, size: size)
        }
        let whole = try await encode(Array(run), size: size) { frames[$0] }
        let warmUpOnly = try await encode(Array(run.lowerBound..<run.lowerBound + warmUp), size: size) { frames[$0] }
        return whole.bytes - warmUpOnly.bytes
    }
}
