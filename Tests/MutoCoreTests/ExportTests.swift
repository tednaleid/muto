// ABOUTME: Tests for the export use case: a render plan pulled through a renderer into an encoder.
// ABOUTME: Uses recording doubles for both ports, so no frame is decoded or encoded.

import Foundation
import MutoCore
import Testing

@Suite("Export")
struct ExportTests {
    private let size = PixelSize(width: 2, height: 2)
    private let output = URL(fileURLWithPath: "/tmp/out.gif")

    private func plan(loopsForever: Bool = true) -> RenderPlan {
        RenderPlan(outputSize: size, loopsForever: loopsForever, frames: [
            PlannedFrame(sourceTime: Time(seconds: 1), delay: Time(seconds: 0.04)),
            PlannedFrame(sourceTime: Time(seconds: 1.5), delay: Time(seconds: 0.03)),
            PlannedFrame(sourceTime: Time(seconds: 6), delay: Time(seconds: 0.04))
        ])
    }

    private func renderer() -> RecordingRenderer {
        RecordingRenderer(info: SourceInfo(duration: Time(seconds: 10), pixelSize: size, nominalFrameRate: 25))
    }

    @Test("every planned frame is read at the output size, in order, through one sequential reader")
    func readsInOrder() async throws {
        let renderer = renderer()
        try await export(plan(), quality: 90, renderer: renderer, encoder: RecordingEncoder(), to: output)
        #expect(renderer.readerRequests.count == 1)
        #expect(renderer.readerRequests.first?.map(\.time.seconds) == [1, 1.5, 6])
        #expect(renderer.readerRequests.first?.allSatisfy { $0.size == size } == true)
        #expect(renderer.requests.isEmpty)
    }

    @Test("each rendered frame reaches the encoder with its planned delay, then the session finishes")
    func encodesWithDelays() async throws {
        let encoder = RecordingEncoder()
        try await export(plan(), quality: 90, renderer: renderer(), encoder: encoder, to: output)
        #expect(encoder.appended.map(\.firstByte) == [1, 2, 3])
        #expect(encoder.appended.map(\.delay.seconds) == [0.04, 0.03, 0.04])
        #expect(encoder.finishCount == 1)
    }

    @Test("the encoder gets the plan's size, frame count and loop setting, the quality, and the output location")
    func settings() async throws {
        let encoder = RecordingEncoder()
        try await export(plan(loopsForever: false), quality: 70, renderer: renderer(), encoder: encoder, to: output)
        #expect(encoder.settings == [EncodeSettings(size: size, frameCount: 3, loopsForever: false, quality: 70)])
        #expect(encoder.outputs == [output])
    }

    @Test("progress is reported after each frame")
    func progress() async throws {
        var reports: [String] = []
        try await export(plan(), quality: 90, renderer: renderer(), encoder: RecordingEncoder(), to: output) { done, total in
            reports.append("\(done)/\(total)")
        }
        #expect(reports == ["1/3", "2/3", "3/3"])
    }
}
