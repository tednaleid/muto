// ABOUTME: Bake-off helper: extracts frames from a video as sRGB PNGs, and writes a GIF with ImageIO.
// ABOUTME: Uses AVFoundation so rotation and HDR tone mapping match what Muto itself will see.

import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

/// Redraws an image into 8-bit sRGB so every encoder gets the same pixels.
func sRGB(_ image: CGImage) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return context.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("cannot create \(url.path)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    if !CGImageDestinationFinalize(destination) { fail("cannot write \(url.path)") }
}

/// Samples `count` frames at `start + i / fps`, each the latest source frame at or before that time.
func extract(source: URL, start: Double, count: Int, fps: Double, maxDimension: Double, outDir: URL) async throws {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: source))
    generator.appliesPreferredTrackTransform = true
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    generator.maximumSize = CGSize(width: maxDimension, height: maxDimension)
    generator.dynamicRangePolicy = .forceSDR
    for index in 0..<count {
        let time = CMTime(seconds: start + Double(index) / fps, preferredTimescale: 60000)
        let image = try await generator.image(at: time).image
        writePNG(sRGB(image), to: outDir.appendingPathComponent(String(format: "f_%04d.png", index)))
    }
}

func writeGIF(frameDir: URL, delaySeconds: Double, output: URL) {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: frameDir.path))?
        .filter { $0.hasSuffix(".png") }.sorted() ?? []
    guard !names.isEmpty,
          let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.gif.identifier as CFString, names.count, nil)
    else { fail("no frames, or cannot create \(output.path)") }
    let loop = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
    CGImageDestinationSetProperties(destination, loop as CFDictionary)
    let frame = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: delaySeconds]]
    for name in names {
        guard let source = CGImageSourceCreateWithURL(frameDir.appendingPathComponent(name) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("cannot read \(name)") }
        CGImageDestinationAddImage(destination, image, frame as CFDictionary)
    }
    if !CGImageDestinationFinalize(destination) { fail("cannot write \(output.path)") }
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "extract" where arguments.count == 7:
    try await extract(
        source: URL(fileURLWithPath: arguments[1]), start: Double(arguments[2])!, count: Int(arguments[3])!,
        fps: Double(arguments[4])!, maxDimension: Double(arguments[5])!, outDir: URL(fileURLWithPath: arguments[6])
    )
case "gif" where arguments.count == 4:
    writeGIF(
        frameDir: URL(fileURLWithPath: arguments[1]), delaySeconds: Double(arguments[2])!,
        output: URL(fileURLWithPath: arguments[3])
    )
default:
    fail("usage: frames extract <source> <start> <count> <fps> <maxDimension> <outDir>\n       frames gif <frameDir> <delaySeconds> <output.gif>")
}
