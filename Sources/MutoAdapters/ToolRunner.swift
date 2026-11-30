// ABOUTME: Runs a command-line program and hands back each line it prints, until it ends.
// ABOUTME: A cancelled task stops the program.

import Foundation

public struct ToolError: Error, CustomStringConvertible {
    public let description: String
}

/// Runs `tool` with `arguments` in `folder`. Each line it prints, to either of its outputs, goes to `eachLine`.
/// A program that ends with a failure is an error that carries the last line it marked as one, or its last line.
func runTool(_ tool: URL, _ arguments: [String], in folder: URL, eachLine: @escaping @Sendable (String) -> Void = { _ in }) async throws {
    let process = Process()
    process.executableURL = tool
    process.arguments = arguments
    process.currentDirectoryURL = folder
    // The program finds no other tools to lean on, so that it does the same on every machine.
    process.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory()]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    nonisolated(unsafe) let running = process
    try await withTaskCancellationHandler {
        try process.run()
        var last = ""
        var failure: String?
        for try await line in pipe.fileHandleForReading.bytes.lines {
            last = line
            if line.hasPrefix("ERROR:") { failure = line }
            eachLine(line)
        }
        process.waitUntilExit()
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else {
            throw ToolError(description: failure ?? (last.isEmpty ? "\(tool.lastPathComponent) failed" : last))
        }
    } onCancel: {
        running.terminate()
    }
}
