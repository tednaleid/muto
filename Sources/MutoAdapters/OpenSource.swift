// ABOUTME: Opens a source file with the frame renderer that suits its contents.
// ABOUTME: The CLI and the app both open sources here, so neither chooses an adapter itself.

import Foundation
import ImageIO
import MutoCore
import UniformTypeIdentifiers

/// A GIF is recognized by its contents, not its name. Anything else is opened as a video.
public func openSource(at url: URL) async throws -> any FrameRenderer {
    if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
       CGImageSourceGetType(source) as String? == UTType.gif.identifier {
        return try ImageIOGIFFrameRenderer(url: url)
    }
    return try await AVFoundationFrameRenderer(url: url)
}
