// ABOUTME: Reads a video's frames in order by decoding it as a stream, which is much faster than seeking for each one.
// ABOUTME: Used for playback and export. It applies the source's rotation and scales while decoding, like the frame renderer.

import AVFoundation
import CoreGraphics
import Foundation
import MutoCore

actor AVFoundationSequentialReader: SequentialFrameReader {
    private struct Sample {
        var time: Double
        var pixels: CVPixelBuffer
    }

    /// Reading a sample blocks its thread until the sample is decoded. Swift's shared threads are few and must not be blocked,
    /// so the reader runs on a queue of its own.
    private let queue = DispatchSerialQueue(label: "muto.sequential-reader")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let asset: AVURLAsset
    /// No frame starts at the end of the source itself, so later times are read as this one.
    private let latestTime: Double
    private var reader: AVAssetReader?
    private var output: AVAssetReaderVideoCompositionOutput?
    /// The frame on show at the time last asked for, and the frame after it.
    private var current: Sample?
    private var next: Sample?
    /// How far the video had been read before the last new start. A damaged file can seem to end at the damage and fail only when it is
    /// read again from beyond it.
    private var readBefore = 0.0
    /// The size the frames being read are scaled to.
    private var readingSize: PixelSize?
    private var converter = VideoFrameConverter()

    /// A time this far past the frames in hand is reached sooner by starting again there than by decoding up to it.
    private static let longestReadAhead = 1.0
    /// A new start begins this long before the time asked for, so that the frame on show at that time is read.
    /// When that frame turns out to begin earlier still, the start is made again with each longer lead-in in turn.
    private static let leadIns = [0.05, 0.5, 5]

    init(asset: AVURLAsset, latestTime: Double) {
        self.asset = asset
        self.latestTime = latestTime
    }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let time = min(max(sourceTime.seconds, 0) + AVFoundationFrameRenderer.startTolerance, latestTime)
        if size != readingSize || needsNewStart(for: time) {
            try await start(at: time, size: size)
        }
        while let following = next, following.time <= time {
            current = following
            next = try readSample()
        }
        guard let pixels = (current ?? next)?.pixels else { throw SourceError.cannotDecodeFrame(0) }
        return try converter.convert(pixels, size: size)
    }

    private func needsNewStart(for time: Double) -> Bool {
        guard reader != nil, let current else { return true }
        return time < current.time || time > (next ?? current).time + Self.longestReadAhead
    }

    private func start(at time: Double, size: PixelSize) async throws {
        for leadIn in Self.leadIns {
            let from = max(0, time - leadIn)
            try await start(from: from, size: size)
            // A first frame that begins after the time means the frame on show then was not read.
            if from == 0 || (next.map { $0.time <= time } ?? false) { return }
        }
        try await start(from: 0, size: size)
    }

    private func start(from: Double, size: PixelSize) async throws {
        reader?.cancelReading()
        readBefore = (next ?? current)?.time ?? readBefore
        current = nil
        next = nil
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let composition = AVVideoComposition(configuration: try await AVVideoComposition.Configuration(for: asset))
        let output = AVAssetReaderVideoCompositionOutput(videoTracks: tracks, videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size.width,
            kCVPixelBufferHeightKey as String: size.height
        ])
        output.videoComposition = composition
        output.alwaysCopiesSampleData = false
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: from, preferredTimescale: 60000), duration: .positiveInfinity)
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? SourceError.cannotDecodeFrame(0) }
        self.reader = reader
        self.output = output
        readingSize = size
        next = try readSample()
    }

    /// The next frame, or nil at the end of the video. A reader that stopped because it failed gives no frame either,
    /// and that is an error: taken for the end, it would leave the last good frame in place of every later one.
    private func readSample() throws -> Sample? {
        guard let buffer = output?.copyNextSampleBuffer(), let pixels = CMSampleBufferGetImageBuffer(buffer) else {
            if let reader, reader.status == .failed {
                let reason = (reader.error as NSError?)?.localizedFailureReason ?? reader.error?.localizedDescription ?? "The file may be damaged."
                throw SourceError.readingStopped(afterSeconds: (next ?? current)?.time ?? readBefore, reason: reason)
            }
            return nil
        }
        return Sample(time: CMSampleBufferGetPresentationTimeStamp(buffer).seconds, pixels: pixels)
    }
}
