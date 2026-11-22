// ABOUTME: Tests for the size estimate: which runs of frames are sampled, and how their sizes become a whole file's.
// ABOUTME: The sampling use case runs against a fake encoder whose files have known sizes.

import Foundation
import MutoCore
import Testing

/// Writes files of a known size: 100 bytes, plus 50 for the first frame and 10 for each frame after it.
private struct SizedEncoder: Encoder {
    func makeSession(settings: EncodeSettings, output: URL) throws -> any EncodeSession {
        Session(output: output)
    }

    struct Session: EncodeSession {
        let output: URL
        var frames = 0

        mutating func append(_ frame: PixelBuffer, delay: Time) throws {
            frames += 1
        }

        mutating func finish() throws {
            try Data(count: 100 + 50 + 10 * (frames - 1)).write(to: output)
        }
    }
}

@Suite("Size estimate")
struct SizeEstimateTests {
    @Test("runs are spread evenly across the plan, each in the middle of its share")
    func runs() {
        #expect(sampleRuns(frameCount: 100, sampling: SizeSampling(runs: 3, runLength: 5)) == [14..<19, 47..<52, 80..<85])
        #expect(sampleRuns(frameCount: 90, sampling: SizeSampling(runs: 2, runLength: 10)) == [17..<27, 62..<72])
    }

    @Test("a plan no longer than the frames that would be sampled is one run of every frame")
    func shortPlan() {
        #expect(sampleRuns(frameCount: 15, sampling: SizeSampling(runs: 3, runLength: 5)) == [0..<15])
        #expect(sampleRuns(frameCount: 1, sampling: SizeSampling(runs: 3, runLength: 5)) == [0..<1])
        #expect(sampleRuns(frameCount: 0, sampling: SizeSampling(runs: 3, runLength: 5)).isEmpty)
    }

    @Test("the estimate is one first frame and the mean of the later frames for every frame after it")
    func extrapolated() {
        let samples = [
            SizeSample(frameCount: 5, bytes: 1400, firstFrameBytes: 1000),
            SizeSample(frameCount: 5, bytes: 2800, firstFrameBytes: 2000)
        ]
        // First frames average 1500; later frames average (400 + 800) / 8 = 150.
        #expect(estimatedBytes(from: samples, frameCount: 101) == 1500 + 150 * 100)
    }

    @Test("a run of every frame gives the file's own size")
    func exact() {
        #expect(estimatedBytes(from: [SizeSample(frameCount: 12, bytes: 5000, firstFrameBytes: 900)], frameCount: 12) == 5000)
        #expect(estimatedBytes(from: [SizeSample(frameCount: 1, bytes: 900, firstFrameBytes: 900)], frameCount: 1) == 900)
        #expect(estimatedBytes(from: [], frameCount: 10) == 0)
    }

    @Test("sampling encodes each run and its first frame, and leaves no files behind")
    func sampled() async throws {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let source = SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 4, height: 2), nominalFrameRate: 25)
        let plan = try MutoCore.plan(Project(fps: 10), source: source, timing: .gif)
        let renderer = RecordingRenderer(info: source)

        let bytes = try await estimateSize(
            of: plan, quality: 90, renderer: renderer, encoder: SizedEncoder(), scratch: scratch,
            sampling: SizeSampling(runs: 3, runLength: 5)
        )

        #expect(plan.frames.count == 100)
        #expect(bytes == 150 + 10 * 99)
        #expect(renderer.requests.count == 15)
        #expect(renderer.requests.first?.time == plan.frames[14].sourceTime)
        #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
    }
}
