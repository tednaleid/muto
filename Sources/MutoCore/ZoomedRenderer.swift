// ABOUTME: A renderer that gives each frame's viewport: the part of the crop a plan's zoom regions show at the frame's source time.
// ABOUTME: Every frame is read at one size, so a reader of frames in order never starts again, and the wrapped renderer resamples the part.

extension PlannedZoom {
    /// The size the crop is read at so that the tightest viewport has the pixels of an output of `size`,
    /// without reading more pixels than the source has unless the output itself is larger.
    func readSize(for size: PixelSize) -> PixelSize {
        let ratio = Double(size.width) / Double(max(frame.width, 1))
        let tightest = regions.map(\.scale).max() ?? 1
        let factor = ratio >= 1 ? ratio : min(1, ratio * tightest)
        return PixelSize(
            width: max(size.width, Int((Double(frame.width) * factor).rounded())),
            height: max(size.height, Int((Double(frame.height) * factor).rounded()))
        )
    }

    /// The part of the crop, read at `readSize`, that a frame sampled at `sourceTime` shows.
    func part(at sourceTime: Time, of readSize: PixelSize) -> Viewport {
        let viewport = viewport(at: sourceTime) ?? Viewport(frame)
        let across = Double(readSize.width) / Double(max(frame.width, 1))
        let down = Double(readSize.height) / Double(max(frame.height, 1))
        return Viewport(
            x: (viewport.x - Double(frame.x)) * across, y: (viewport.y - Double(frame.y)) * down,
            width: viewport.width * across, height: viewport.height * down
        )
    }
}

extension FrameRenderer {
    /// A renderer of the viewports that `zoom` gives of this one's frames.
    public func zoomed(by zoom: PlannedZoom) -> any FrameRenderer {
        ZoomedRenderer(renderer: self, cropped: cropped(to: zoom.frame), zoom: zoom)
    }
}

private struct ZoomedRenderer<Renderer: FrameRenderer>: FrameRenderer {
    let renderer: Renderer
    let cropped: any FrameRenderer
    let zoom: PlannedZoom

    var info: SourceInfo {
        var info = renderer.info
        info.pixelSize = zoom.frame.size
        return info
    }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let readSize = zoom.readSize(for: size)
        return try viewport(of: try await cropped.frame(at: sourceTime, size: readSize), at: sourceTime, size: size)
    }

    func makeSequentialReader() -> any SequentialFrameReader {
        ZoomedReader(reader: cropped.makeSequentialReader(), zoomed: self)
    }

    func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        try renderer.drawing(captions, on: frame)
    }

    func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        try renderer.resampling(frame, part: part, to: size)
    }

    /// The part of `frame`, which is the crop, that is shown at `sourceTime`, at `size`.
    func viewport(of frame: PixelBuffer, at sourceTime: Time, size: PixelSize) throws -> PixelBuffer {
        let part = zoom.part(at: sourceTime, of: frame.size)
        let whole = Viewport(x: 0, y: 0, width: Double(frame.size.width), height: Double(frame.size.height))
        return part == whole && frame.size == size ? frame : try renderer.resampling(frame, part: part, to: size)
    }
}

private struct ZoomedReader<Renderer: FrameRenderer>: SequentialFrameReader {
    let reader: any SequentialFrameReader
    let zoomed: ZoomedRenderer<Renderer>

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let readSize = zoomed.zoom.readSize(for: size)
        return try zoomed.viewport(of: try await reader.frame(at: sourceTime, size: readSize), at: sourceTime, size: size)
    }
}
