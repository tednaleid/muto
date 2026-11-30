// ABOUTME: Encoder that writes GIF with Apple's ImageIO. No dependency; the baseline that always works.
// ABOUTME: ImageIO keeps every appended frame until the file is finalized and ignores the quality setting.

import CoreGraphics
import Foundation
import ImageIO
import MutoCore
import UniformTypeIdentifiers

public enum EncodeError: Error, CustomStringConvertible {
    case cannotCreate(URL)
    case cannotFinish(URL)

    public var description: String {
        switch self {
        case .cannotCreate(let url): "cannot create \(url.path)"
        case .cannotFinish(let url): "cannot finish writing \(url.path)"
        }
    }
}

public struct ImageIOGIFEncoder: Encoder {
    public init() {}

    public func makeSession(settings: EncodeSettings, output: URL) throws -> any EncodeSession {
        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL, UTType.gif.identifier as CFString, settings.frameCount, nil
        ) else { throw EncodeError.cannotCreate(output) }
        if settings.loopsForever {
            let loop = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
            CGImageDestinationSetProperties(destination, loop as CFDictionary)
        }
        return Session(destination: destination, output: output)
    }

    struct Session: EncodeSession {
        let destination: CGImageDestination
        let output: URL

        mutating func append(_ frame: PixelBuffer, delay: Time) throws {
            let properties = [kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: delay.seconds,
                kCGImagePropertyGIFUnclampedDelayTime: delay.seconds
            ]]
            CGImageDestinationAddImage(destination, try frame.makeCGImage(), properties as CFDictionary)
        }

        mutating func finish() throws {
            guard CGImageDestinationFinalize(destination) else { throw EncodeError.cannotFinish(output) }
        }
    }
}
