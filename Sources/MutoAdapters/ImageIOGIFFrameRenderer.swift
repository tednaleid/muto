// ABOUTME: FrameRenderer for GIF files, read with ImageIO, which composes each frame onto the ones before it.
// ABOUTME: Reports each frame's own delay, so the planner can keep the source's timing.

import CoreGraphics
import Foundation
import ImageIO
import MutoCore
import UniformTypeIdentifiers

public final class ImageIOGIFFrameRenderer: FrameRenderer, @unchecked Sendable {
    public let info: SourceInfo
    private let source: CGImageSource
    /// The source time at which each frame starts to be displayed.
    private let frameStarts: [Double]
    /// One image source is shared by every caller, and is read by one at a time.
    private let lock = NSLock()

    /// Browsers show a delay of 0 or 1 centisecond as 10, so that is how long such a frame lasts.
    private static let shortestHonouredDelay = 0.015
    private static let delayShownForShorter = 0.1
    /// Frame starts are sums of delays, so one can sit a rounding error above the time asked for.
    private static let startTolerance = 1e-6

    /// Reads the size and every frame's delay. No frame is decoded.
    public init(url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetType(source) as String? == UTType.gif.identifier,
              CGImageSourceGetCount(source) > 0,
              let first = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = first[kCGImagePropertyPixelWidth] as? Int,
              let height = first[kCGImagePropertyPixelHeight] as? Int
        else { throw SourceError.notAGIF(url) }

        let delays = (0..<CGImageSourceGetCount(source)).map { index -> Double in
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let stored = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0
            return stored < Self.shortestHonouredDelay ? Self.delayShownForShorter : stored
        }
        let duration = delays.reduce(0, +)
        self.source = source
        self.frameStarts = delays.indices.map { delays[..<$0].reduce(0, +) }
        self.info = SourceInfo(
            duration: Time(seconds: duration),
            pixelSize: PixelSize(width: width, height: height),
            nominalFrameRate: Double(delays.count) / duration,
            frameDurations: delays.map { Time(seconds: $0) }
        )
    }

    public func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let index = frameStarts.lastIndex { $0 <= sourceTime.seconds + Self.startTolerance } ?? 0
        let image = lock.withLock { CGImageSourceCreateImageAtIndex(source, index, nil) }
        guard let image else { throw SourceError.cannotDecodeFrame(index) }
        return try PixelBuffer(drawing: image, size: size)
    }
}
