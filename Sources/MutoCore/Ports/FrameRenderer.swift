// ABOUTME: The port that turns a source time into a composed frame at the output size.
// ABOUTME: Decoding, rotation, colour conversion and scaling all happen behind it.

public protocol FrameRenderer: Sendable {
    var info: SourceInfo { get }

    /// The source frame whose display interval contains `sourceTime`, scaled to `size`.
    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer

    /// A reader for playback, which asks for frames in order and needs them quickly.
    func makeSequentialReader() -> any SequentialFrameReader

    /// `frame` with `captions` drawn over it, each placed and sized as a fraction of the frame.
    func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer

    /// The part of `frame` inside `part`, which is in the frame's own pixels and need not be whole ones, scaled to `size`.
    func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer
}

/// Frames asked for one after another in increasing source time, as playback asks for them.
/// A time earlier than the one before, or far ahead of it, is allowed and costs a new start.
public protocol SequentialFrameReader: Sendable {
    /// The source frame whose display interval contains `sourceTime`, scaled to `size`.
    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer
}

extension FrameRenderer {
    /// A renderer with no faster way to read frames in order reads each one as usual.
    public func makeSequentialReader() -> any SequentialFrameReader {
        RendererSequentialReader(renderer: self)
    }
}

private struct RendererSequentialReader<Renderer: FrameRenderer>: SequentialFrameReader {
    let renderer: Renderer

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        try await renderer.frame(at: sourceTime, size: size)
    }
}
