// ABOUTME: The options that describe an edit, shared by `muto render` and `muto plan`: a source, a project file, and flags.
// ABOUTME: Flags change what they name in the project file's edit; Core turns their text into a project.

import ArgumentParser
import Foundation
import MutoCore

struct EditOptions: ParsableArguments {
    @Argument(help: "The video or GIF to read. It may be left out when --project names a file that names its source.")
    var source: String?

    @Option(help: "A project file to read the edit from. The options given beside it change what they name.")
    var project: String?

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

    @Option(help: "A subtitle file whose entries become captions, with their times in source seconds: SRT, or YouTube's json3, which gives a caption for each word.")
    var subtitles: String?

    @Option(help: "The height of caption text as a fraction of the output's height, 0.02 to 0.5. Defaults to 0.08.")
    var captionSize: Double?

    @Option(help: "The colour of caption text, as #RRGGBB. Defaults to white.")
    var captionColor: String?

    @Option(help: "The centre of caption text, as x,y fractions of the frame from its top left. Defaults to 0.5,0.9.")
    var captionPosition: String?

    /// The source to read and the edit to make of it: the project file's, changed by the flags.
    func edit() throws -> (source: URL, project: Project) {
        let file = try project.map(readProjectFile)
        let sourceURL: URL
        if let source {
            sourceURL = URL(fileURLWithPath: source)
        } else if let project, let named = file?.source {
            sourceURL = MutoCore.sourceURL(named: named, inProjectFileAt: URL(fileURLWithPath: project))
        } else {
            throw ValidationError(project == nil ? "Give a source, or a project file with --project." : "The project file names no source; give one.")
        }
        do {
            var options = RenderOptions(
                trim: trim, segments: segment, speed: speed, crop: crop, fps: fps, loop: loopMode, quality: quality, width: width, height: height, scale: scale
            )
            options.captions = caption
            options.subtitles = try subtitles.map(readSubtitles) ?? []
            options.captionSize = captionSize
            options.captionColor = captionColor
            options.captionPosition = captionPosition
            return (sourceURL, try options.project(over: file?.project ?? Project()))
        } catch let error as OptionError {
            throw ValidationError(error.description)
        }
    }

    /// The project file at `path`. Its problems are printed with their key paths, and errors among them end the command.
    private func readProjectFile(_ path: String) throws -> ProjectFile {
        guard let data = FileManager.default.contents(atPath: path), let text = String(data: data, encoding: .utf8) else {
            throw ValidationError("cannot read \(path)")
        }
        do {
            let decoded = try decodeProjectFile(text)
            report(decoded.warnings, in: path)
            return decoded.file
        } catch {
            report(error.problems, in: path)
            throw ExitCode(2)
        }
    }

    /// The captions in a subtitle file, read as its extension says. Entries that cannot be read are reported and left out;
    /// a file with none that can is an error.
    private func readSubtitles(_ path: String) throws -> [Caption] {
        guard let data = FileManager.default.contents(atPath: path) else {
            throw ValidationError("cannot read \(path)")
        }
        let file = parseSubtitles(data, fileExtension: URL(fileURLWithPath: path).pathExtension)
        guard !file.captions.isEmpty else {
            throw ValidationError("\(path) has no subtitles that can be read; it must be an SRT file, or a json3 file named .json3")
        }
        if file.skipped > 0 {
            FileHandle.standardError.write(Data("\(path): \(file.skipped) entries could not be read and were left out\n".utf8))
        }
        return file.captions
    }
}

/// Prints each problem to standard error with its key path, after `place` when one is given.
func report(_ problems: [Problem], in place: String? = nil) {
    for problem in problems {
        let line = (place.map { "\($0): " } ?? "") + "\(problem.keyPath): \(problem.message)\n"
        FileHandle.standardError.write(Data(line.utf8))
    }
}

/// The plan of a project for a source. A project that cannot be planned has its problems printed and ends the command.
func planOrExit(_ project: Project, source: SourceInfo) throws -> RenderPlan {
    do {
        return try MutoCore.plan(project, source: source, timing: .gif)
    } catch {
        report(error.problems)
        throw ExitCode(2)
    }
}
