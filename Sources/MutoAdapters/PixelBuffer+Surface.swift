// ABOUTME: Copies a PixelBuffer into a surface, memory that the screen's compositor reads as it is.
// ABOUTME: An image given to a layer is copied on the main thread instead, which for a 4K frame takes longer than one refresh.

import Accelerate
import CoreVideo
import IOSurface
import MutoCore

extension PixelBuffer {
    public func makeSurface() throws -> IOSurface {
        let properties: [IOSurfacePropertyKey: Any] = [
            .width: size.width, .height: size.height, .bytesPerElement: Self.bytesPerPixel, .pixelFormat: kCVPixelFormatType_32BGRA
        ]
        guard let surface = IOSurface(properties: properties) else { throw PixelConversionError.cannotCreateImage }
        surface.lock(options: [], seed: nil)
        defer { surface.unlock(options: [], seed: nil) }
        let (width, height) = (vImagePixelCount(size.width), vImagePixelCount(size.height))
        let result = bytes.withUnsafeBytes { pixels in
            var source = vImage_Buffer(
                data: UnsafeMutableRawPointer(mutating: pixels.baseAddress), height: height, width: width, rowBytes: size.width * Self.bytesPerPixel
            )
            var output = vImage_Buffer(data: surface.baseAddress, height: height, width: width, rowBytes: surface.bytesPerRow)
            return vImagePermuteChannels_ARGB8888(&source, &output, [2, 1, 0, 3], vImage_Flags(kvImageNoFlags))
        }
        guard result == kvImageNoError else { throw PixelConversionError.cannotCreateImage }
        if let space = sRGB().copyPropertyList() { surface.setAttachment(space, forKey: kIOSurfaceColorSpace as String) }
        return surface
    }
}
