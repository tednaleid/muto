// ABOUTME: FrameRenderer for GIF files, read with ImageIO, which composes each frame onto the ones before it.
// ABOUTME: Reports each frame's own delay, and gives each reader of frames in order a decoder of its own.

import CoreGraphics
import Foundation
import ImageIO
import MutoCore
import UniformTypeIdentifiers

public final class ImageIOGIFFrameRenderer: FrameRenderer, @unchecked Sendable {
    public let info: SourceInfo
    /// Opens the GIF afresh, for a decoder that keeps its own place in it.
    private let openSource: @Sendable () -> CGImageSource?
    /// The source time at which each frame starts to be displayed.
    private let frameStarts: [Double]
    /// Decodes the frames asked for one at a time, in any order.
    private let decoder: GIFDecoder

    /// Browsers show a delay of 0 or 1 centisecond as 10, so that is how long such a frame lasts.
    private static let shortestHonouredDelay = 0.015
    private static let delayShownForShorter = 0.1
    /// Frame starts are sums of delays, so one can sit a rounding error above the time asked for.
    private static let startTolerance = 1e-6

    /// Reads the size and every frame's delay. No frame is decoded.
    public convenience init(url: URL) throws {
        try self.init(failure: .notAGIF(url)) { CGImageSourceCreateWithURL(url as CFURL, nil) }
    }

    /// The same for a GIF held in memory.
    public convenience init(data: Data) throws {
        try self.init(failure: .notGIFData) { CGImageSourceCreateWithData(data as CFData, nil) }
    }

    private init(failure: SourceError, openSource: @escaping @Sendable () -> CGImageSource?) throws {
        guard let source = openSource(),
              CGImageSourceGetType(source) as String? == UTType.gif.identifier,
              CGImageSourceGetCount(source) > 0,
              let first = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = first[kCGImagePropertyPixelWidth] as? Int,
              let height = first[kCGImagePropertyPixelHeight] as? Int
        else { throw failure }

        let delays = (0..<CGImageSourceGetCount(source)).map { index -> Double in
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let stored = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0
            return stored < Self.shortestHonouredDelay ? Self.delayShownForShorter : stored
        }
        let duration = delays.reduce(0, +)
        self.openSource = openSource
        self.decoder = GIFDecoder(source: source)
        self.frameStarts = delays.indices.map { delays[..<$0].reduce(0, +) }
        self.info = SourceInfo(
            duration: Time(seconds: duration),
            pixelSize: PixelSize(width: width, height: height),
            nominalFrameRate: Double(delays.count) / duration,
            frameDurations: delays.map { Time(seconds: $0) }
        )
    }

    public func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        try decoder.frame(index(at: sourceTime), size: size)
    }

    /// A reader with a decoder of its own, so that frames asked of the renderer or of another reader
    /// do not send it back to the start of the file.
    public func makeSequentialReader() -> any SequentialFrameReader {
        let own = openSource().map { GIFDecoder(source: $0) }
        return Reader(renderer: self, decoder: own ?? decoder)
    }

    public func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        try drawCaptions(captions, on: frame)
    }

    public func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        try frame.resampled(part: part, to: size)
    }

    private func index(at sourceTime: Time) -> Int {
        frameStarts.lastIndex { $0 <= sourceTime.seconds + Self.startTolerance } ?? 0
    }

    private struct Reader: SequentialFrameReader {
        let renderer: ImageIOGIFFrameRenderer
        let decoder: GIFDecoder

        func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
            try decoder.frame(renderer.index(at: sourceTime), size: size)
        }
    }
}

/// One ImageIO image source. It decodes a frame quickly when the frame follows the last one it decoded;
/// for an earlier frame it starts again from the first, and for a later one it decodes every frame between.
private final class GIFDecoder: @unchecked Sendable {
    private let source: CGImageSource
    private let lock = NSLock()

    init(source: CGImageSource) {
        self.source = source
    }

    /// The image source keeps its place in the file as a frame is drawn, so one caller at a time creates and draws.
    func frame(_ index: Int, size: PixelSize) throws -> PixelBuffer {
        try lock.withLock {
            guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else {
                throw SourceError.cannotDecodeFrame(index)
            }
            return try PixelBuffer(drawing: image, size: size)
        }
    }
}
