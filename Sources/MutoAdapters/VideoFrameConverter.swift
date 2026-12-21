// ABOUTME: Turns a decoded video frame into a PixelBuffer: the same pixels as drawing it into one gives, on all of the Mac's cores.
// ABOUTME: Drawing converts the color on one core, which for a 4K frame takes longer than decoding it.

import Accelerate
import CoreGraphics
import CoreVideo
import MutoCore
import VideoToolbox

/// Converts the frames of one video, which all have the same format and color space.
struct VideoFrameConverter {
    private var converter: vImageConverter?

    /// `pixels` as sRGB bytes at `size`.
    mutating func convert(_ pixels: CVPixelBuffer, size: PixelSize) throws -> PixelBuffer {
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &image)
        guard let image else { throw PixelConversionError.cannotCreateImage }
        if converter == nil { converter = Self.converter(from: image) }
        // Only drawing can scale, or bring HDR into the range of sRGB.
        guard Self.hasOrdinaryRange(pixels), let converter, image.width == size.width, image.height == size.height,
              let bytes = Self.bytes(of: pixels, size: size, through: converter), let buffer = PixelBuffer(size: size, bytes: bytes) else {
            return try PixelBuffer(drawing: image, size: size)
        }
        return buffer
    }

    /// Whether the frame is known not to be HDR. The image made from an HDR frame does not say that it is, but the frame does.
    private static func hasOrdinaryRange(_ pixels: CVPixelBuffer) -> Bool {
        let transfer = CVBufferCopyAttachment(pixels, kCVImageBufferTransferFunctionKey, nil) as? String
        return [kCVImageBufferTransferFunction_ITU_R_709_2, kCVImageBufferTransferFunction_sRGB].contains { $0 as String == transfer }
    }

    private static func converter(from image: CGImage) -> vImageConverter? {
        guard let space = image.colorSpace,
              var source = vImage_CGImageFormat(
                bitsPerComponent: image.bitsPerComponent, bitsPerPixel: image.bitsPerPixel, colorSpace: space, bitmapInfo: image.bitmapInfo
              ),
              var output = vImage_CGImageFormat(bitsPerComponent: 8, bitsPerPixel: 32, colorSpace: sRGB(), bitmapInfo: rgbaBitmapInfo)
        else { return nil }
        return vImageConverter_CreateWithCGImageFormat(&source, &output, nil, vImage_Flags(kvImageNoFlags), nil)?.takeRetainedValue()
    }

    private static func bytes(of pixels: CVPixelBuffer, size: PixelSize, through converter: vImageConverter) -> [UInt8]? {
        guard CVPixelBufferLockBaseAddress(pixels, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pixels) else { return nil }
        let (width, height) = (vImagePixelCount(size.width), vImagePixelCount(size.height))
        var source = vImage_Buffer(data: base, height: height, width: width, rowBytes: CVPixelBufferGetBytesPerRow(pixels))
        var isConverted = false
        let count = size.pixelCount * PixelBuffer.bytesPerPixel
        let bytes = [UInt8](unsafeUninitializedCapacity: count) { storage, filled in
            var output = vImage_Buffer(data: storage.baseAddress, height: height, width: width, rowBytes: size.width * PixelBuffer.bytesPerPixel)
            isConverted = vImageConvert_AnyToAny(converter, &source, &output, nil, vImage_Flags(kvImageNoFlags)) == kvImageNoError
            filled = isConverted ? count : 0
        }
        return isConverted ? bytes : nil
    }
}
