// ABOUTME: `muto render`: plans an edit of a source and encodes it to a file.
// ABOUTME: The edit comes from the shared edit options; this file only reads and writes.

import ArgumentParser
import Foundation
import MutoAdapters
import MutoCore

struct Render: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Render a source to a GIF.")

    @OptionGroup var options: EditOptions

    @Option(name: [.short, .long], help: "Where to write. Defaults to <source name>-muto.gif beside the source.")
    var output: String?

    @Option(help: "The GIF encoder: muto or imageio.")
    var encoder: EncoderChoice = .muto

    @Flag(help: "Replace the output file if it exists.")
    var overwrite = false

    @Flag(help: "Print an estimate of the output's size in bytes and write no output.")
    var estimate = false

    func run() async throws {
        let (sourceURL, project) = try options.edit()
        let outputURL = output.map { URL(fileURLWithPath: $0) } ?? defaultOutputURL(forSource: sourceURL, fileExtension: "gif")
        var isFolder: ObjCBool = false
        if !estimate, FileManager.default.fileExists(atPath: outputURL.path, isDirectory: &isFolder), isFolder.boolValue {
            throw ValidationError("\(outputURL.path) is a folder. Give the output a file name.")
        }
        if !estimate, FileManager.default.fileExists(atPath: outputURL.path), !overwrite {
            throw ValidationError("\(outputURL.path) exists. Pass --overwrite to replace it.")
        }

        let renderer = try await openSource(at: sourceURL)
        let plan = try planOrExit(project, source: renderer.info)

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
}
