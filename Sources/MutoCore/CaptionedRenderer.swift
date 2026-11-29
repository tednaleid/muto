// ABOUTME: Draws a plan's captions over the frames of a renderer, each while its range holds the frame's source time.
// ABOUTME: The drawing is the wrapped renderer's own; this decides which captions a frame gets, after the crop (rule 12).

extension RenderPlan {
    /// The captions shown on a frame sampled at `sourceTime`, in the project's order.
    public func captions(at sourceTime: Time) -> [PlannedCaption] {
        captions.filter { $0.range.contains(sourceTime) }
    }
}

extension FrameRenderer {
    /// A renderer of this one's frames with `captions` drawn over them. With no captions it is this renderer.
    public func captioned(_ captions: [PlannedCaption]) -> any FrameRenderer {
        captions.isEmpty ? self : CaptionedRenderer(renderer: self, captions: captions)
    }

    /// A renderer of the plan's frames as they are exported: each one's viewport of the crop, with its captions over it.
    public func composed(for plan: RenderPlan) -> any FrameRenderer {
        (plan.zoom.map { zoomed(by: $0) } ?? cropped(to: plan.crop)).captioned(plan.captions)
    }
}

private struct CaptionedRenderer<Renderer: FrameRenderer>: FrameRenderer {
    let renderer: Renderer
    let captions: [PlannedCaption]

    var info: SourceInfo { renderer.info }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        try drawing(shown(at: sourceTime), on: try await renderer.frame(at: sourceTime, size: size))
    }

    func makeSequentialReader() -> any SequentialFrameReader {
        CaptionedReader(reader: renderer.makeSequentialReader(), captioned: self)
    }

    func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        captions.isEmpty ? frame : try renderer.drawing(captions, on: frame)
    }

    func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        try renderer.resampling(frame, part: part, to: size)
    }

    func shown(at sourceTime: Time) -> [PlannedCaption] {
        captions.filter { $0.range.contains(sourceTime) }
    }
}

private struct CaptionedReader<Renderer: FrameRenderer>: SequentialFrameReader {
    let reader: any SequentialFrameReader
    let captioned: CaptionedRenderer<Renderer>

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        try captioned.drawing(captioned.shown(at: sourceTime), on: try await reader.frame(at: sourceTime, size: size))
    }
}
