// ABOUTME: Tests for the size estimate: which frames are measured, and how a small profile of the plan becomes a file size.
// ABOUTME: The measuring use case runs against a fake encoder whose files have known sizes.

import Foundation
import MutoCore
import Testing

/// Writes files of a known size: 40 bytes, plus two bytes a pixel for the first frame and a quarter of a byte a pixel for each frame after it.
/// A frame filled with `costlyValue` costs a hundred times as much.
private struct SizedEncoder: Encoder {
    var costlyValue: UInt8?

    static func bytes(frameCount: Int, size: PixelSize) -> Int {
        40 + size.pixelCount * 2 + (frameCount - 1) * size.pixelCount / 4
    }

    func makeSession(settings: EncodeSettings, output: URL) throws -> any EncodeSession {
        Session(output: output, size: settings.size, costlyValue: costlyValue)
    }

    struct Session: EncodeSession {
        let output: URL
        let size: PixelSize
        let costlyValue: UInt8?
        var bytesWritten = 40

        mutating func append(_ frame: PixelBuffer, delay: Time) throws {
            let cost = bytesWritten == 40 ? size.pixelCount * 2 : size.pixelCount / 4
            bytesWritten += frame.bytes[0] == costlyValue ? cost * 100 : cost
        }

        mutating func finish() throws {
            try Data(count: bytesWritten).write(to: output)
        }
    }
}

@Suite("Size estimate")
struct SizeEstimateTests {
    private let sampling = SizeSampling(runs: 5, warmUp: 2, measured: 3, profileDivisor: 4, profileFloor: 8)
    private let source = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 64, height: 32), nominalFrameRate: 25)

    private func estimate(_ plan: RenderPlan, renderer: RecordingRenderer, encoder: SizedEncoder = SizedEncoder()) async throws -> Int {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let bytes = try await estimateSize(
            of: plan, quality: 90, renderer: renderer, encoder: encoder, scratch: scratch, sampling: sampling
        )
        #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
        return bytes
    }

    private let evenRuns = [7..<12, 27..<32, 47..<52, 67..<72, 87..<92]

    private func runs(_ frames: [Range<Int>], shares: [Int]) -> [SampleRun] {
        zip(frames, shares).map { SampleRun(frames: $0, shares: $1) }
    }

    @Test("frames that cost the same, or whose cost is not known, get runs spread evenly, each in the middle of its share")
    func spreadRuns() {
        #expect(sampleRuns(frameCosts: Array(repeating: 30, count: 100), sampling: sampling) == runs(evenRuns, shares: [1, 1, 1, 1, 1]))
        #expect(sampleRuns(frameCosts: Array(repeating: 0, count: 100), sampling: sampling) == runs(evenRuns, shares: [1, 1, 1, 1, 1]))
    }

    @Test("runs go where the bytes are: each has its measured frames around the middle of an equal share of the later frames' cost")
    func placedRuns() {
        // The first frame is measured on its own, so its cost places nothing.
        var costs = [9000] + Array(repeating: 0, count: 99)
        costs[40] = 100
        costs[41] = 100
        costs[80] = 800
        // The shares' middles fall at 100, 300, 500, 700 and 900 of 1000: frame 40, then frame 80 four times.
        // One run stands for every share whose middle it holds.
        #expect(sampleRuns(frameCosts: costs, sampling: sampling) == runs([37..<42, 77..<82], shares: [1, 4]))
    }

    @Test("runs may overlap, so that each has its own frame among its measured frames")
    func crowdedRuns() {
        var costs = Array(repeating: 0, count: 100)
        costs[40] = 100
        costs[43] = 400
        // Frame 40 holds the first share's middle and frame 43 the other four; the first run measures frames 39 to 41.
        #expect(sampleRuns(frameCosts: costs, sampling: sampling) == runs([37..<42, 40..<45], shares: [1, 4]))
    }

    @Test("a run never reaches past the last frame")
    func runsAtTheEnd() {
        var costs = Array(repeating: 0, count: 100)
        costs[99] = 500
        #expect(sampleRuns(frameCosts: costs, sampling: sampling) == runs([95..<100], shares: [5]))
    }

    @Test("frames no more than twice those the runs would hold are not sampled")
    func shortPlan() {
        #expect(!isSampled(frameCount: 50, sampling: sampling))
        #expect(isSampled(frameCount: 51, sampling: sampling))
    }

    @Test("a first guess at an edited output's size is the size before the edit, scaled by the frames and the pixels the edit changed")
    func rescaled() {
        func plan(frames: Int, width: Int, height: Int) -> RenderPlan {
            let frame = PlannedFrame(sourceTime: .zero, delay: Time(seconds: 0.04))
            return RenderPlan(outputSize: PixelSize(width: width, height: height), loopsForever: true, frames: Array(repeating: frame, count: frames))
        }
        let before = plan(frames: 100, width: 640, height: 360)
        #expect(rescaledBytes(8_000_000, from: before, to: plan(frames: 150, width: 640, height: 360)) == 12_000_000)
        #expect(rescaledBytes(8_000_000, from: before, to: plan(frames: 100, width: 320, height: 180)) == 2_000_000)
        #expect(rescaledBytes(8_000_000, from: before, to: plan(frames: 50, width: 320, height: 180)) == 1_000_000)
        #expect(rescaledBytes(8_000_000, from: before, to: before) == 8_000_000)
        #expect(rescaledBytes(8_000_000, from: plan(frames: 0, width: 640, height: 360), to: before) == 8_000_000)
    }

    @Test("an output estimated at no more than the limit is encoded in full without being asked")
    func backgroundEncode() {
        #expect(encodesInBackground(estimatedBytes: 3_000_000))
        #expect(encodesInBackground(estimatedBytes: backgroundEncodeLimit))
        #expect(!encodesInBackground(estimatedBytes: backgroundEncodeLimit + 1))
    }

    @Test("the forward frames of a plan end where its source time first goes back")
    func forwardFrames() throws {
        let forever = try plan(Project(fps: 10), source: source, timing: .gif)
        let palindrome = try plan(Project(fps: 10, loop: .palindrome), source: source, timing: .gif)
        #expect(forwardFrameCount(of: forever) == 100)
        #expect(palindrome.frames.count == 198)
        #expect(forwardFrameCount(of: palindrome) == 100)
    }

    @Test("the profile is the output divided on each side")
    func profile() {
        #expect(profileSize(of: PixelSize(width: 960, height: 480), sampling: sampling) == PixelSize(width: 240, height: 120))
        #expect(profileSize(of: PixelSize(width: 480, height: 960), sampling: sampling) == PixelSize(width: 120, height: 240))
    }

    @Test("the profile's longer side is not divided to less than the floor, and an output smaller than that is its own profile")
    func profileFloor() {
        var sampling = sampling
        sampling.profileFloor = 240
        #expect(profileSize(of: PixelSize(width: 414, height: 315), sampling: sampling) == PixelSize(width: 240, height: 183))
        #expect(profileSize(of: PixelSize(width: 200, height: 100), sampling: sampling) == PixelSize(width: 200, height: 100))
    }

    @Test("the later frames of the profile are scaled by what the measured frames cost at full size, and the first frame is added")
    func scaled() {
        var measurement = SizeMeasurement()
        measurement.firstFrameBytes = 9000
        measurement.profileBytes = 2500
        measurement.profileFirstFrameBytes = 500
        measurement.profileFrameCount = 101
        measurement.runs = [
            RunMeasurement(frameCount: 3, bytes: 2000, profileBytes: 100, shares: 1),
            RunMeasurement(frameCount: 3, bytes: 6000, profileBytes: 600, shares: 4)
        ]
        // The profile's later frames come to 2000 bytes. A full-size frame costs 20 times its profile in one share
        // and 10 times in the other four, which is 12 times over all five.
        #expect(estimatedBytes(from: measurement, frameCount: 101) == 9000 + 2000 * 12)
        // A plan with twice as many frames after the first has twice the later bytes.
        #expect(estimatedBytes(from: measurement, frameCount: 201) == 9000 + 4000 * 12)
    }

    @Test("when the profile's measured frames came to nothing, each later frame costs the mean measured frame")
    func emptyProfile() {
        var measurement = SizeMeasurement()
        measurement.firstFrameBytes = 9000
        measurement.profileFrameCount = 101
        measurement.runs = [
            RunMeasurement(frameCount: 3, bytes: 90, profileBytes: 0, shares: 1),
            RunMeasurement(frameCount: 3, bytes: 30, profileBytes: 0, shares: 1)
        ]
        #expect(estimatedBytes(from: measurement, frameCount: 101) == 9000 + 20 * 100)
    }

    @Test("a long plan is read once at the profile's size, and at full size only for its first frame and the runs")
    func sampled() async throws {
        let plan = try MutoCore.plan(Project(fps: 10), source: source, timing: .gif)
        let renderer = RecordingRenderer(info: source)
        let bytes = try await estimate(plan, renderer: renderer)

        #expect(bytes == SizedEncoder.bytes(frameCount: 100, size: plan.outputSize))
        let profile = renderer.readerRequests.first { $0.first?.size == PixelSize(width: 16, height: 8) }
        let full = renderer.readerRequests.first { $0.first?.size == plan.outputSize }
        let runFrames = evenRuns.flatMap { Array($0) }.map { plan.frames[$0].sourceTime }
        #expect(renderer.readerRequests.count == 2)
        // The profile's reader reads every frame, then the runs' frames again to measure them at its size.
        #expect(profile?.map(\.time) == plan.frames.map(\.sourceTime) + runFrames)
        #expect(full?.map(\.time) == [plan.frames[0].sourceTime] + runFrames)
    }

    @Test("the runs are placed by what each frame added to the profile's file")
    func placedByProfile() async throws {
        let plan = try MutoCore.plan(Project(fps: 10), source: source, timing: .gif)
        let renderer = RecordingRenderer(info: source)
        // The recording renderer fills each frame with its number, so the profile's 61st frame is the costly one.
        _ = try await estimate(plan, renderer: renderer, encoder: SizedEncoder(costlyValue: 61))
        let full = renderer.readerRequests.first { $0.first?.size == plan.outputSize }
        #expect(full?.filter { $0.time == plan.frames[60].sourceTime }.count == 1)
        // Three of the five shares have their middle in the costly frame, so three runs are read.
        #expect(full?.count == 16)
    }

    /// Sampling that profiles no more than 40 frames, in chunks of 10.
    private var chunked: SizeSampling {
        var sampling = sampling
        sampling.profileFrameLimit = 40
        sampling.profileChunk = 10
        return sampling
    }

    @Test("a plan within the profile's limit is profiled whole, and a longer one in chunks of consecutive frames from its first to its last")
    func chunks() {
        #expect(profileChunks(frameCount: 40, sampling: chunked) == [0..<40])
        #expect(profileChunks(frameCount: 1000, sampling: chunked) == [0..<10, 330..<340, 660..<670, 990..<1000])
        #expect(profileChunks(frameCount: 41, sampling: chunked) == [0..<10, 10..<20, 20..<30, 31..<41])
        #expect(profileChunks(frameCount: 5000, sampling: sampling) == [0..<5000])
    }

    @Test("in a profile of chunks, a run is the plan's frames around the costly frame of its chunk")
    func chunkedRuns() {
        let chunks = [0..<10, 330..<340, 660..<670, 990..<1000]
        var costs = Array(repeating: 0, count: 40)
        costs[25] = 100
        #expect(sampleRuns(frameCosts: costs, chunks: chunks, sampling: chunked) == runs([662..<667], shares: [5]))
    }

    @Test("a run stays within its chunk, and the cost of the jump to a chunk, which its first frames carry, places nothing")
    func chunkEdges() {
        let chunks = [0..<10, 330..<340, 660..<670, 990..<1000]
        var costs = Array(repeating: 0, count: 40)
        costs[19] = 100
        costs[20] = 9000
        costs[21] = 9000
        #expect(sampleRuns(frameCosts: costs, chunks: chunks, sampling: chunked) == runs([335..<340], shares: [5]))
    }

    @Test("a profile of one chunk places its runs as a whole profile does")
    func oneChunk() {
        var costs = [9000] + Array(repeating: 0, count: 99)
        costs[40] = 100
        costs[80] = 900
        #expect(sampleRuns(frameCosts: costs, chunks: [0..<100], sampling: sampling) == sampleRuns(frameCosts: costs, sampling: sampling))
    }

    @Test("a plan longer than the profile's limit is read at the profile's size only in its chunks, and is estimated as well")
    func chunkedEstimate() async throws {
        let plan = try MutoCore.plan(Project(fps: 10), source: source, timing: .gif)
        let renderer = RecordingRenderer(info: source)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let bytes = try await estimateSize(of: plan, quality: 90, renderer: renderer, encoder: SizedEncoder(), scratch: scratch, sampling: chunked)

        #expect(bytes == SizedEncoder.bytes(frameCount: 100, size: plan.outputSize))
        let profile = try #require(renderer.readerRequests.first { $0.first?.size == PixelSize(width: 16, height: 8) })
        let chunkFrames = [0..<10, 30..<40, 60..<70, 90..<100].flatMap { Array($0) }
        #expect(profile.prefix(40).map(\.time) == chunkFrames.map { plan.frames[$0].sourceTime })
        // After the chunks, the runs: five frames each, every one a frame of a chunk.
        let runTimes = profile.dropFirst(40).map(\.time)
        #expect(!runTimes.isEmpty && runTimes.count % 5 == 0)
        #expect(runTimes.allSatisfy { time in chunkFrames.contains { plan.frames[$0].sourceTime == time } })
    }

    @Test("a rough size is the plan's frames and pixels at what a pixel of a quiet clip comes to")
    func rough() throws {
        let plan = try MutoCore.plan(Project(fps: 10), source: source, timing: .gif)
        #expect(roughBytes(of: plan) == Int(100 * 64 * 32 * quietBytesPerPixel))
    }

    @Test("a palindrome is measured on its forward frames, and its backward frames cost the same")
    func palindrome() async throws {
        let plan = try MutoCore.plan(Project(fps: 10, loop: .palindrome), source: source, timing: .gif)
        let renderer = RecordingRenderer(info: source)
        let bytes = try await estimate(plan, renderer: renderer)

        #expect(bytes == SizedEncoder.bytes(frameCount: 198, size: plan.outputSize))
        #expect(renderer.readerRequests.map(\.count).sorted() == [26, 125])
    }

    @Test("a short plan is encoded whole, so the estimate is the file's own size")
    func exact() async throws {
        let plan = try MutoCore.plan(Project(segments: [TimeRange(start: .zero, end: Time(seconds: 3))], fps: 10), source: source, timing: .gif)
        let renderer = RecordingRenderer(info: source)
        let bytes = try await estimate(plan, renderer: renderer)

        #expect(bytes == SizedEncoder.bytes(frameCount: 30, size: plan.outputSize))
        #expect(renderer.readerRequests.count == 1)
        #expect(renderer.readerRequests.first?.map(\.time) == plan.frames.map(\.sourceTime))
        #expect(renderer.readerRequests.first?.allSatisfy { $0.size == plan.outputSize } == true)
    }
}
