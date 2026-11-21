// ABOUTME: Reads a video's frames in order by decoding it as a stream, which is much faster than seeking for each one.
// ABOUTME: Used for playback. It applies the source's rotation and converts to SDR colour, like the frame renderer.

import AVFoundation
import CoreGraphics
import Foundation
import MutoCore
import VideoToolbox

actor AVFoundationSequentialReader: SequentialFrameReader {
    private struct Sample {
        var time: Double
        var pixels: CVPixelBuffer
    }

    private let asset: AVURLAsset
    /// No frame starts at the end of the source itself, so later times are read as this one.
    private let latestTime: Double
    private var reader: AVAssetReader?
    private var output: AVAssetReaderVideoCompositionOutput?
    /// The frame on show at the time last asked for, and the frame after it.
    private var current: Sample?
    private var next: Sample?

    /// A time this far past the frames in hand is reached sooner by starting again there than by decoding up to it.
    private static let longestReadAhead = 1.0
    /// A new start begins this long before the time asked for, so that the frame on show at that time is read.
    private static let leadIn = 0.5

    init(asset: AVURLAsset, latestTime: Double) {
        self.asset = asset
        self.latestTime = latestTime
    }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let time = min(max(sourceTime.seconds, 0), latestTime)
        if needsNewStart(for: time) {
            try await start(at: time)
        }
        while let following = next, following.time <= time {
            current = following
            next = readSample()
        }
        guard let pixels = (current ?? next)?.pixels else { throw SourceError.cannotDecodeFrame(0) }
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &image)
        guard let image else { throw SourceError.cannotDecodeFrame(0) }
        return try PixelBuffer(drawing: image, size: size)
    }

    private func needsNewStart(for time: Double) -> Bool {
        guard reader != nil, let current else { return true }
        return time < current.time || time > (next ?? current).time + Self.longestReadAhead
    }

    private func start(at time: Double) async throws {
        reader?.cancelReading()
        current = nil
        next = nil
        let tracks = try await asset.loadTracks(withMediaType: .video)
        var configuration = try await AVVideoComposition.Configuration(for: asset)
        configuration.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        configuration.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        configuration.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        let composition = AVVideoComposition(configuration: configuration)
        let output = AVAssetReaderVideoCompositionOutput(videoTracks: tracks, videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.videoComposition = composition
        output.alwaysCopiesSampleData = false
        let reader = try AVAssetReader(asset: asset)
        let from = CMTime(seconds: max(0, time - Self.leadIn), preferredTimescale: 60000)
        reader.timeRange = CMTimeRange(start: from, duration: .positiveInfinity)
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? SourceError.cannotDecodeFrame(0) }
        self.reader = reader
        self.output = output
        next = readSample()
    }

    private func readSample() -> Sample? {
        guard let buffer = output?.copyNextSampleBuffer(), let pixels = CMSampleBufferGetImageBuffer(buffer) else { return nil }
        return Sample(time: CMSampleBufferGetPresentationTimeStamp(buffer).seconds, pixels: pixels)
    }
}
