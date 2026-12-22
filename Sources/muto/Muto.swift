// ABOUTME: Entry point of the muto command-line tool.
// ABOUTME: A thin shell: it parses arguments and calls Core and the adapters.

import ArgumentParser

@main
struct Muto: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "muto",
        abstract: "Edit part of a video or an existing GIF into an animated image.",
        version: "0.6.1",
        subcommands: [Open.self, Info.self, Render.self, Fetch.self, Plan.self, Init.self, EncodeFrames.self]
    )
}
