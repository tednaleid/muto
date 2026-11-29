// ABOUTME: `muto encode-frames`: encodes a directory of numbered image files to a GIF.
// ABOUTME: A hidden command for the bake-off, so every encoder there is given identical pixels.

import ArgumentParser
import Foundation
import MutoAdapters
import MutoCore

/// Treats image files, in name order, as the frames of a source with a constant frame rate.
struct ImageSequenceRenderer: FrameRenderer {
    let files: [URL]
    let fps: Double
    let info: SourceInfo

    init(directory: URL, fps: Double) throws {
        files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "png" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard let first = files.first else { throw ValidationError("no PNG files in \(directory.path)") }
        self.fps = fps
        info = SourceInfo(
            duration: Time(seconds: Double(files.count) / fps), pixelSize: try PixelBuffer(imageFileAt: first).size, nominalFrameRate: fps
        )
    }

    func frame(at sourceTime: Time, size: PixelSize) async throws -> PixelBuffer {
        let index = min(files.count - 1, max(0, Int((sourceTime.seconds * fps).rounded())))
        return try PixelBuffer(imageFileAt: files[index])
    }

    func drawing(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
        try drawCaptions(captions, on: frame)
    }

    func resampling(_ frame: PixelBuffer, part: Viewport, to size: PixelSize) throws -> PixelBuffer {
        try frame.resampled(part: part, to: size)
    }
}

struct EncodeFrames: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "encode-frames",
        abstract: "Encode a directory of numbered PNG files to a GIF, replacing the output file.",
        shouldDisplay: false
    )

    @Argument(help: "The directory of PNG files, in name order.")
    var directory: String

    @Option(help: "Frames per second.")
    var fps: Double

    @Option(help: "Quality, 1 to 100.")
    var quality: Int = 90

    @Option(help: "The GIF encoder: imageio or muto.")
    var encoder: EncoderChoice = .muto

    @Option(name: [.short, .long], help: "Where to write.")
    var output: String

    func run() async throws {
        let renderer = try ImageSequenceRenderer(directory: URL(fileURLWithPath: directory), fps: fps)
        let plan: RenderPlan
        do {
            plan = try MutoCore.plan(Project(fps: .fixed(fps), quality: quality), source: renderer.info, timing: .gif)
        } catch {
            throw ValidationError(error.problems.map { "\($0.keyPath): \($0.message)" }.joined(separator: "; "))
        }
        try await export(plan, quality: quality, renderer: renderer, encoder: encoder.encoder, to: URL(fileURLWithPath: output))
    }
}
