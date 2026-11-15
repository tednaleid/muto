// ABOUTME: Bake-off helper: extracts frames from a video as sRGB PNGs, writes a GIF with ImageIO, and measures a GIF against its frames.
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

/// An image as red, green and blue averaged over 2x2 blocks. Averaging stands in for the eye,
/// which blends neighbouring dithered pixels, so a well-dithered image is not marked down for its noise.
func halved(_ image: CGImage) -> [Float] {
    let width = image.width
    let height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    bytes.withUnsafeMutableBytes { storage in
        let context = CGContext(
            data: storage.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    var result = [Float](repeating: 0, count: (width / 2) * (height / 2) * 3)
    for y in 0..<height / 2 {
        for x in 0..<width / 2 {
            for channel in 0..<3 {
                var sum = 0
                for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
                    sum += Int(bytes[((y * 2 + dy) * width + x * 2 + dx) * 4 + channel])
                }
                result[(y * (width / 2) + x) * 3 + channel] = Float(sum) / 4
            }
        }
    }
    return result
}

/// Prints two numbers for a GIF made from the frames in `frameDir`.
/// `psnr`: how close each GIF frame is to its source frame, in decibels; higher is closer.
/// `temporal`: how far the change from one GIF frame to the next strays from the change in the source,
/// in colour levels; lower means less flicker and less lag.
func measure(frameDir: URL, gif: URL) {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: frameDir.path))?.filter { $0.hasSuffix(".png") }.sorted() ?? []
    guard !names.isEmpty, let source = CGImageSourceCreateWithURL(gif as CFURL, nil) else { fail("no frames, or cannot read \(gif.path)") }
    func sourceFrame(_ index: Int) -> [Float] {
        guard let file = CGImageSourceCreateWithURL(frameDir.appendingPathComponent(names[index]) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(file, 0, nil) else { fail("cannot read \(names[index])") }
        return halved(image)
    }
    let count = CGImageSourceGetCount(source)
    let delays = (0..<count).map { index -> Double in
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gifProperties = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        return gifProperties?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0.1
    }
    let total = delays.reduce(0, +)
    var elapsed = 0.0
    var squaredError = 0.0
    var temporalError = 0.0
    var samples = 0.0
    var previous: (output: [Float], source: [Float])?
    for index in 0..<count {
        // GIFs differ in how they round delays and which frames they merge, so frames are matched by time.
        let sourceIndex = min(names.count - 1, Int((elapsed / total * Double(names.count)).rounded()))
        elapsed += delays[index]
        guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else { fail("cannot decode frame \(index)") }
        let output = halved(image)
        let original = sourceFrame(sourceIndex)
        guard output.count == original.count else { fail("the GIF and its frames differ in size") }
        for position in output.indices {
            let difference = Double(output[position] - original[position])
            squaredError += difference * difference
            if let previous {
                temporalError += abs(Double(output[position] - previous.output[position]) - Double(original[position] - previous.source[position]))
            }
        }
        samples += Double(output.count)
        previous = (output, original)
    }
    let psnr = 10 * log10(255 * 255 / (squaredError / samples))
    let temporal = count > 1 ? temporalError / (samples * Double(count - 1) / Double(count)) : 0
    print(String(format: "{\"psnr\": %.2f, \"temporal\": %.3f}", psnr, temporal))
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
case "measure" where arguments.count == 3:
    measure(frameDir: URL(fileURLWithPath: arguments[1]), gif: URL(fileURLWithPath: arguments[2]))
default:
    fail("usage: frames extract <source> <start> <count> <fps> <maxDimension> <outDir>\n       frames gif <frameDir> <delaySeconds> <output.gif>\n       frames measure <frameDir> <gif>")
}
