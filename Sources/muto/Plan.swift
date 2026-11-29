// ABOUTME: `muto plan`: prints the render plan of an edit without encoding anything.
// ABOUTME: With --json the whole plan is printed, frame by frame, in a form that stays the same between versions.

import ArgumentParser
import Foundation
import MutoAdapters
import MutoCore

struct Plan: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Print the frames an edit would give, without encoding them.")

    @OptionGroup var options: EditOptions

    @Flag(help: "Print the whole plan as JSON.")
    var json = false

    func run() async throws {
        let (sourceURL, project) = try options.edit()
        let plan = try planOrExit(project, source: try await openSource(at: sourceURL).info)
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(bytes: try encoder.encode(plan), encoding: .utf8) ?? "")
        } else {
            print("frames    \(plan.frames.count)")
            print("duration  \(String(format: "%.3f", plan.duration.seconds)) s")
            print("size      \(plan.outputSize.width)x\(plan.outputSize.height)")
            print("loop      \(plan.loopsForever ? "forever" : "none")")
            print("captions  \(plan.captions.count)")
            print("zoom      \(plan.zoom?.regions.count ?? 0)")
        }
    }
}
