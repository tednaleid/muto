// ABOUTME: `muto render`: plans an edit of a source and encodes it to a file.
// ABOUTME: Option text is turned into a project by Core; this file only reads and writes.

import ArgumentParser
import Foundation
import MutoAdapters
import MutoCore

struct Render: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Render a source to a GIF.")

    @Argument(help: "The video or GIF to read.")
    var source: String

    @Option(name: [.short, .long], help: "Where to write. Defaults to <source name>-edited.gif beside the source.")
    var output: String?

    @Option(help: "The part to keep, as start:end in seconds. Either side may be omitted.")
    var trim: String?

    @Option(help: "A part to keep, as start:end in seconds. Give it again for each part; the footage between them is cut. Not given with --trim.")
    var segment: [String] = []

    @Option(help: "How many times faster than the source the output plays, 0.25 to 4.")
    var speed: Double?

    @Option(help: "The part of the frame to keep, as x,y,width,height in source pixels from the top left.")
    var crop: String?

    @Option(help: "Output frames per second, or source to keep a GIF's own frames. Defaults to source for a GIF, and for a video to its rate divided by a whole number.")
    var fps: String?

    @Option(name: .customLong("loop"), help: "none, forever or palindrome.")
    var loopMode: String?

    @Option(help: "Quality, 1 to 100.")
    var quality: Int?

    @Option(help: "Output width in pixels. The height follows from the frame's shape unless it is given too.")
    var width: Int?

    @Option(help: "Output height in pixels. The width follows from the frame's shape unless it is given too.")
    var height: Int?

    @Option(help: "Output size as a multiple of the frame's size, for example 0.5. Not given with a width or height.")
    var scale: Double?

    @Option(help: "Text drawn over the output, as start:end:text with the times in source seconds. Give it again for each caption.")
    var caption: [String] = []

    @Option(help: "An SRT subtitle file whose entries become captions, with their times in source seconds.")
    var srt: String?

    @Option(help: "The height of caption text as a fraction of the output's height, 0.02 to 0.5. Defaults to 0.08.")
    var captionSize: Double?

    @Option(help: "The colour of caption text, as #RRGGBB. Defaults to white.")
    var captionColor: String?

    @Option(help: "The centre of caption text, as x,y fractions of the frame from its top left. Defaults to 0.5,0.9.")
    var captionPosition: String?

    @Option(help: "The GIF encoder: muto or imageio.")
    var encoder: EncoderChoice = .muto

    @Flag(help: "Replace the output file if it exists.")
    var overwrite = false

    @Flag(help: "Print an estimate of the output's size in bytes and write no output.")
    var estimate = false

    func run() async throws {
        let sourceURL = URL(fileURLWithPath: source)
        let outputURL = output.map { URL(fileURLWithPath: $0) } ?? defaultOutputURL(forSource: sourceURL, fileExtension: "gif")
        if !estimate, FileManager.default.fileExists(atPath: outputURL.path), !overwrite {
            throw ValidationError("\(outputURL.path) exists. Pass --overwrite to replace it.")
        }

        let subtitles = try srt.map(readSubtitles) ?? []
        let project: Project
        do {
            var options = RenderOptions(
                trim: trim, segments: segment, speed: speed, crop: crop, fps: fps, loop: loopMode, quality: quality, width: width, height: height, scale: scale
            )
            options.captions = caption
            options.subtitles = subtitles
            options.captionSize = captionSize
            options.captionColor = captionColor
            options.captionPosition = captionPosition
            project = try options.project()
        } catch {
            throw ValidationError(error.description)
        }

        let renderer = try await openSource(at: sourceURL)
        let plan: RenderPlan
        do {
            plan = try MutoCore.plan(project, source: renderer.info, timing: .gif)
        } catch {
            for problem in error.problems {
                FileHandle.standardError.write(Data("\(problem.keyPath): \(problem.message)\n".utf8))
            }
            throw ExitCode(2)
        }

        if estimate {
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("muto-estimate-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: scratch) }
            print(try await estimateSize(of: plan, quality: project.quality, renderer: renderer, encoder: encoder.encoder, scratch: scratch))
            return
        }

        try await export(plan, quality: project.quality, renderer: renderer, encoder: encoder.encoder, to: outputURL) { done, total in
            FileHandle.standardError.write(Data("\rframe \(done) of \(total)".utf8))
        }
        FileHandle.standardError.write(Data("\n".utf8))
        print(outputURL.path)
    }

    /// The captions in an SRT file. Entries that cannot be read are reported and left out; a file with none that can is an error.
    private func readSubtitles(_ path: String) throws -> [Caption] {
        guard let data = FileManager.default.contents(atPath: path) else {
            throw ValidationError("cannot read \(path)")
        }
        let file = parseSRT(data)
        guard !file.captions.isEmpty else {
            throw ValidationError("\(path) has no subtitles that can be read; it must be an SRT file")
        }
        if file.skipped > 0 {
            FileHandle.standardError.write(Data("\(path): \(file.skipped) entries could not be read and were left out\n".utf8))
        }
        return file.captions
    }
}
