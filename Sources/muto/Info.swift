// ABOUTME: `muto info`: prints the facts about a source that the planner uses.
// ABOUTME: With --json the output is machine-readable.

import ArgumentParser
import Foundation
import MutoAdapters
import MutoCore

struct Info: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Print a source's duration, size and frame rate.")

    @Argument(help: "The video or GIF to read.")
    var source: String

    @Flag(help: "Print JSON.")
    var json = false

    func run() async throws {
        let info = try await openSource(at: URL(fileURLWithPath: source)).info
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(bytes: try encoder.encode(info), encoding: .utf8) ?? "")
        } else {
            print("duration    \(String(format: "%.3f", info.duration.seconds)) s")
            print("size        \(info.pixelSize.width)x\(info.pixelSize.height)")
            print("frame rate  \(String(format: "%.3f", info.nominalFrameRate)) fps (nominal)")
            if let frames = info.frameDurations {
                print("frames      \(frames.count), each with its own delay")
            }
        }
    }
}
