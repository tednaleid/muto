// ABOUTME: Conversions between Core's PixelBuffer and CGImage, both as 8-bit sRGB RGBA.
// ABOUTME: The single place where frame bytes cross between Core and Core Graphics.

import CoreGraphics
import Foundation
import ImageIO
import MutoCore

enum PixelConversionError: Error {
    case cannotCreateImage
    case cannotCreateContext
    case cannotReadImage(URL)
}

let rgbaBitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)

func sRGB() -> CGColorSpace {
    CGColorSpace(name: CGColorSpace.sRGB)!
}

extension PixelBuffer {
    public func makeCGImage() throws -> CGImage {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(
                width: size.width, height: size.height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: size.width * PixelBuffer.bytesPerPixel, space: sRGB(), bitmapInfo: rgbaBitmapInfo,
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              )
        else { throw PixelConversionError.cannotCreateImage }
        return image
    }

    /// Reads the first image of a file at its own pixel size.
    public init(imageFileAt url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw PixelConversionError.cannotReadImage(url)
        }
        try self.init(drawing: image, size: PixelSize(width: image.width, height: image.height))
    }

    /// The part of the frame inside `part`, which need not be whole pixels, scaled to `size`.
    public func resampled(part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        let across = Double(size.width) / part.width
        let down = Double(size.height) / part.height
        // Core Graphics measures from the bottom left, and the part from the top left.
        let below = Double(self.size.height) - part.y - part.height
        return try PixelBuffer(drawing: try makeCGImage(), size: size, in: CGRect(
            x: -part.x * across, y: -below * down, width: Double(self.size.width) * across, height: Double(self.size.height) * down
        ))
    }

    /// Draws the image into a buffer of exactly `size`, converting to sRGB and scaling if needed.
    init(drawing image: CGImage, size: PixelSize) throws {
        try self.init(drawing: image, size: size, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
    }

    /// Draws the image at `rect` of a buffer of `size`, in Core Graphics' coordinates. What falls outside the buffer is left out.
    private init(drawing image: CGImage, size: PixelSize, in rect: CGRect) throws {
        var bytes = [UInt8](repeating: 0, count: size.pixelCount * PixelBuffer.bytesPerPixel)
        let drawn = bytes.withUnsafeMutableBytes { storage -> Bool in
            guard let context = CGContext(
                data: storage.baseAddress, width: size.width, height: size.height, bitsPerComponent: 8,
                bytesPerRow: size.width * PixelBuffer.bytesPerPixel, space: sRGB(), bitmapInfo: rgbaBitmapInfo.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: rect)
            return true
        }
        guard drawn, let buffer = PixelBuffer(size: size, bytes: bytes) else {
            throw PixelConversionError.cannotCreateContext
        }
        self = buffer
    }
}
