// ABOUTME: A pixel size and a frame of 8-bit sRGB RGBA bytes.
// ABOUTME: PixelBuffer is the only frame type that crosses the Encoder port.

public struct PixelSize: Hashable, Codable, Sendable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public var pixelCount: Int {
        width * height
    }
}

public struct PixelBuffer: Equatable, Sendable {
    public static let bytesPerPixel = 4

    public let size: PixelSize
    /// Rows from the top, four bytes per pixel in the order red, green, blue, alpha.
    public let bytes: [UInt8]

    /// Returns nil when the size is not positive or the byte count does not match it.
    public init?(size: PixelSize, bytes: [UInt8]) {
        guard size.width > 0, size.height > 0,
              bytes.count == size.pixelCount * Self.bytesPerPixel else {
            return nil
        }
        self.size = size
        self.bytes = bytes
    }
}

extension PixelSize {
    /// This size scaled down, keeping its shape, so that neither side exceeds `maxDimension`. Never scaled up.
    public func scaled(toFit maxDimension: Int) -> PixelSize {
        let longest = max(width, height)
        guard longest > maxDimension, longest > 0 else { return self }
        let factor = Double(maxDimension) / Double(longest)
        return PixelSize(
            width: max(1, Int((Double(width) * factor).rounded())),
            height: max(1, Int((Double(height) * factor).rounded()))
        )
    }
}
