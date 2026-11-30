// ABOUTME: The port through which composed frames become an encoded animated image.
// ABOUTME: Only Core types cross it, so any encoder library or program can sit behind it.

import Foundation

public struct EncodeSettings: Equatable, Sendable {
    public var size: PixelSize
    /// The number of frames that will be appended. Some container writers need it before the first frame.
    public var frameCount: Int
    public var loopsForever: Bool
    /// 1 to 100.
    public var quality: Int

    public init(size: PixelSize, frameCount: Int, loopsForever: Bool, quality: Int) {
        self.size = size
        self.frameCount = frameCount
        self.loopsForever = loopsForever
        self.quality = quality
    }
}

public protocol Encoder: Sendable {
    /// The session writes the encoded file to `output`, so a large result is never held in memory.
    func makeSession(settings: EncodeSettings, output: URL) throws -> any EncodeSession
}

public protocol EncodeSession {
    /// The delay is already quantized by the planner for the output format.
    mutating func append(_ frame: PixelBuffer, delay: Time) throws

    /// Completes the file at the session's output location.
    mutating func finish() throws

    /// The bytes written to the output so far. A session may hold its newest frame back,
    /// and one that cannot tell until it finishes gives 0.
    var bytesWritten: Int { get }
}

extension EncodeSession {
    public var bytesWritten: Int { 0 }
}
