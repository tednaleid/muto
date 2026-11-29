// ABOUTME: The crop: a rectangle of the source frame in pixels, and a renderer that gives only that part of each frame.
// ABOUTME: The whole frame is read at the size that brings the crop to the size asked for, and the rest is cut away.

/// A rectangle of whole pixels, with its origin at the top left of the frame.
public struct PixelRect: Hashable, Codable, Sendable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var size: PixelSize {
        PixelSize(width: width, height: height)
    }
}

/// The size of the frame the output is made from: the project's crop, or the whole source frame.
public func frameSize(of project: Project, in source: SourceInfo) -> PixelSize {
    project.crop?.size ?? source.pixelSize
}

extension PixelBuffer {
    /// The part of the frame inside `rect`, or nil when `rect` is empty or reaches outside the frame.
    public func cropped(to rect: PixelRect) -> PixelBuffer? {
        guard rect.width > 0, rect.height > 0, rect.x >= 0, rect.y >= 0,
              rect.x + rect.width <= size.width, rect.y + rect.height <= size.height else { return nil }
        var part: [UInt8] = []
        part.reserveCapacity(rect.width * rect.height * Self.bytesPerPixel)
        for row in rect.y..<rect.y + rect.height {
            let start = (row * size.width + rect.x) * Self.bytesPerPixel
            part += bytes[start..<start + rect.width * Self.bytesPerPixel]
        }
        return PixelBuffer(size: rect.size, bytes: part)
    }
}

/// How a crop is read: the size to read the whole frame at, and the part of that frame to keep.
public struct CropRead: Equatable, Sendable {
    public var frameSize: PixelSize
    public var region: PixelRect

    public init(frameSize: PixelSize, region: PixelRect) {
        self.frameSize = frameSize
        self.region = region
    }
}

/// How to read `crop` of a frame of size `frame` so that it comes out at `size`.
/// The part kept is whole pixels, so at a reduced size its edges may be up to half a pixel from the crop's.
public func cropRead(of crop: PixelRect, in frame: PixelSize, at size: PixelSize) -> CropRead {
    func scaled(_ length: Int, by output: Int, over cropped: Int) -> Int {
        Int((Double(length) * Double(output) / Double(max(cropped, 1))).rounded())
    }
    let frameSize = PixelSize(
        width: max(scaled(frame.width, by: size.width, over: crop.width), size.width),
        height: max(scaled(frame.height, by: size.height, over: crop.height), size.height)
    )
    return CropRead(frameSize: frameSize, region: PixelRect(
        x: min(scaled(crop.x, by: size.width, over: crop.width), frameSize.width - size.width),
        y: min(scaled(crop.y, by: size.height, over: crop.height), frameSize.height - size.height),
        width: size.width, height: size.height
    ))
}

/// A renderer gave a frame of a size other than the one asked for, so the crop could not be cut from it.
public struct CropOutsideFrame: Error {}

extension FrameRenderer {
    /// A renderer of the part of this one's frames inside `crop`. No crop, or a crop of the whole frame, gives this renderer.
    public func cropped(to crop: PixelRect?) -> any FrameRenderer {
        guard let crop, crop != PixelRect(x: 0, y: 0, width: info.pixelSize.width, height: info.pixelSize.height) else { return self }
        return CroppedRenderer(renderer: self, crop: crop)
    }
}

private struct CroppedRenderer<Renderer: FrameRenderer>: FrameRenderer {
    let renderer: Renderer
    let crop: PixelRect

    var info: SourceInfo {
        var info = renderer.info
        info.pixelSize = crop.size
        return info
    }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let read = cropRead(of: crop, in: renderer.info.pixelSize, at: size)
        guard let part = try await renderer.frame(at: sourceTime, size: read.frameSize).cropped(to: read.region) else {
            throw CropOutsideFrame()
        }
        return part
    }

    func makeSequentialReader() -> any SequentialFrameReader {
        CroppedReader(reader: renderer.makeSequentialReader(), frame: renderer.info.pixelSize, crop: crop)
    }

    func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        try renderer.drawing(captions, on: frame)
    }

    func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        try renderer.resampling(frame, part: part, to: size)
    }
}

private struct CroppedReader: SequentialFrameReader {
    let reader: any SequentialFrameReader
    let frame: PixelSize
    let crop: PixelRect

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let read = cropRead(of: crop, in: frame, at: size)
        guard let part = try await reader.frame(at: sourceTime, size: read.frameSize).cropped(to: read.region) else {
            throw CropOutsideFrame()
        }
        return part
    }
}
