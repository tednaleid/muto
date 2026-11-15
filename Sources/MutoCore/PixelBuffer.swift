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
