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

private let rgbaBitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)

private func sRGB() -> CGColorSpace {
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

    /// Draws the image into a buffer of exactly `size`, converting to sRGB and scaling if needed.
    init(drawing image: CGImage, size: PixelSize) throws {
        var bytes = [UInt8](repeating: 0, count: size.pixelCount * PixelBuffer.bytesPerPixel)
        let drawn = bytes.withUnsafeMutableBytes { storage -> Bool in
            guard let context = CGContext(
                data: storage.baseAddress, width: size.width, height: size.height, bitsPerComponent: 8,
                bytesPerRow: size.width * PixelBuffer.bytesPerPixel, space: sRGB(), bitmapInfo: rgbaBitmapInfo.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
            return true
        }
        guard drawn, let buffer = PixelBuffer(size: size, bytes: bytes) else {
            throw PixelConversionError.cannotCreateContext
        }
        self = buffer
    }
}
