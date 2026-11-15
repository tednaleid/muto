// ABOUTME: The port that turns a source time into a composed frame at the output size.
// ABOUTME: Decoding, rotation, colour conversion and scaling all happen behind it.

public protocol FrameRenderer: Sendable {
    var info: SourceInfo { get }

    /// The source frame whose display interval contains `sourceTime`, scaled to `size`.
    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer
}
