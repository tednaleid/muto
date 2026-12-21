// ABOUTME: FrameRenderer for video files that AVFoundation can open (MP4 and MOV).
// ABOUTME: Applies the source's rotation, tone-maps HDR to SDR and scales to the requested size.

import AVFoundation
import CoreGraphics
import Foundation
import MutoCore

public enum SourceError: Error, CustomStringConvertible {
    case noVideoTrack(URL)
    /// The file could not be read as a video at all. `reason` is the system's sentence for why.
    case cannotOpen(URL, reason: String)
    case notAGIF(URL)
    /// Bytes in memory that were to be read as a GIF.
    case notGIFData
    case cannotDecodeFrame(Int)
    /// Reading the video's frames in order stopped before its end. `reason` is the system's sentence for why.
    case readingStopped(afterSeconds: Double, reason: String)

    public var description: String {
        switch self {
        case .noVideoTrack(let url): "\(url.lastPathComponent) has no video track that can be read"
        case .cannotOpen(let url, let reason): "\(url.lastPathComponent) cannot be opened. \(reason)"
        case .notAGIF(let url): "\(url.lastPathComponent) is not a GIF that can be read"
        case .notGIFData: "the data is not a GIF that can be read"
        case .cannotDecodeFrame(let index): "frame \(index + 1) of the source cannot be decoded"
        case .readingStopped(let seconds, let reason):
            "the video cannot be read past \(String(format: "%.2f", seconds)) seconds. \(reason)"
        }
    }
}

public struct AVFoundationFrameRenderer: FrameRenderer {
    public let info: SourceInfo
    private let asset: AVURLAsset

    /// Reads the source's duration, size and nominal frame rate. Nothing is read per frame.
    public init(url: URL) async throws {
        // A video fetched above 1080p is VP9, which opens only once its decoder has been asked for.
        _ = readsVP9
        let asset = AVURLAsset(url: url)
        do {
            guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                throw SourceError.noVideoTrack(url)
            }
            let (naturalSize, transform, frameRate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
            let duration = try await asset.load(.duration)
            let shortestFrame = try await track.load(.minFrameDuration)
            let rotated = CGRect(origin: .zero, size: naturalSize).applying(transform)
            self.asset = asset
            self.info = SourceInfo(
                duration: Time(seconds: duration.seconds),
                pixelSize: PixelSize(width: Int(abs(rotated.width).rounded()), height: Int(abs(rotated.height).rounded())),
                nominalFrameRate: Self.exactRate(nominal: frameRate, shortestFrame: shortestFrame)
            )
        } catch let error as SourceError {
            throw error
        } catch {
            // The system's error prints as its domain, codes and the file's whole URL. Its failure reason is the part worth reading.
            throw SourceError.cannotOpen(url, reason: (error as NSError).localizedFailureReason ?? error.localizedDescription)
        }
    }

    /// The nominal rate is given to seven digits, and a frame's time worked out from it is a frame out some minutes
    /// into a source. Where the frames are all of one length the shortest one gives the same rate exactly.
    private static func exactRate(nominal: Float, shortestFrame: CMTime) -> Double {
        let nominal = Double(nominal)
        guard shortestFrame.isNumeric, shortestFrame.seconds > 0 else { return nominal }
        let exact = 1 / shortestFrame.seconds
        return abs(exact - nominal) < nominal * 0.000_01 ? exact : nominal
    }

    /// A time this soon before a frame's start shows that frame. Many files round their frames' times, to a 600th or a 1000th of a second,
    /// and a frame whose time was rounded up would be missed at the time its rate gives, and the frame before it shown twice.
    static let startTolerance = 0.002

    public func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: size.width, height: size.height)
        generator.dynamicRangePolicy = .forceSDR
        // The last frame is displayed up to the end, but no frame starts at the end itself.
        let latest = max(0, info.duration.seconds - Self.endMargin)
        let time = CMTime(seconds: min(max(sourceTime.seconds, 0) + Self.startTolerance, latest), preferredTimescale: 60000)
        let image = try await generator.image(at: time).image
        return try PixelBuffer(drawing: image, size: size)
    }

    public func makeSequentialReader() -> any SequentialFrameReader {
        AVFoundationSequentialReader(asset: asset, latestTime: max(0, info.duration.seconds - Self.endMargin))
    }

    public func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        try drawCaptions(captions, on: frame)
    }

    public func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        try frame.resampled(part: part, to: size)
    }

    private static let endMargin = 0.001
}
