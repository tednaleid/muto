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
    // The handler is set before the program starts, so that no end is too soon to be noticed. Waiting with waitUntilExit can
    // miss one, and then never returns.
    let (ended, end) = AsyncStream<Void>.makeStream()
    process.terminationHandler = { _ in end.finish() }
    try await withTaskCancellationHandler {
        try Task.checkCancellation()
        try process.run()
        // A cancellation that came before the program was running had nothing to stop.
        if Task.isCancelled { process.terminate() }
        var last = ""
        var failure: String?
        for await line in lines(from: pipe.fileHandleForReading) {
            last = line
            if line.hasPrefix("ERROR:") { failure = line }
            eachLine(line)
        }
        for await _ in ended {}
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else {
            throw ToolError(description: failure ?? (last.isEmpty ? "\(tool.lastPathComponent) failed" : last))
        }
    } onCancel: {
        if process.isRunning { process.terminate() }
    }
}

/// The lines that arrive at `handle`, without the empty ones, until its other end is closed. A carriage return ends a line too.
/// FileHandle's own lines are read one handle at a time in the whole process, so a program that prints nothing would hold up the others.
private func lines(from handle: FileHandle) -> AsyncStream<String> {
    AsyncStream { lines in
        let partial = PartialLine()
        handle.readabilityHandler = { handle in
            let data = handle.availableData
            for line in data.isEmpty ? partial.end() : partial.take(data) { lines.yield(line) }
            if data.isEmpty { lines.finish() }
        }
        lines.onTermination = { _ in handle.readabilityHandler = nil }
    }
}

/// What has arrived of a line whose end has not. Only a handle's readability handler uses it, which is called once at a time.
private final class PartialLine: @unchecked Sendable {
    private var bytes = Data()

    /// The lines that `data` completes.
    func take(_ data: Data) -> [String] {
        bytes.append(data)
        var parts = bytes.split(omittingEmptySubsequences: false) { $0 == UInt8(ascii: "\n") || $0 == UInt8(ascii: "\r") }
        bytes = Data(parts.removeLast())
        return parts.filter { !$0.isEmpty }.map(Self.text)
    }

    /// The line that was left without an end.
    func end() -> [String] { bytes.isEmpty ? [] : [Self.text(bytes)] }

    private static func text(_ bytes: Data) -> String { String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) ?? "" }
}
