// ABOUTME: Contract tests for running a command-line program: that its end is always noticed, and that it can be stopped.
// ABOUTME: They run the system's own small programs, and need no network.

import Foundation
@testable import MutoAdapters
import Testing

@Suite("Running a program")
struct ToolRunnerTests {
    private let shell = URL(fileURLWithPath: "/bin/sh")
    private let folder = FileManager.default.temporaryDirectory

    @Test("the end of a program is noticed however soon it comes", .timeLimit(.minutes(1)))
    func quickPrograms() async throws {
        let (shell, folder) = (shell, folder)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    for _ in 0..<40 { try await runTool(shell, ["-c", "echo done"], in: folder) }
                }
            }
            try await group.waitForAll()
        }
    }

    @Test("a program that fails is an error with the line it marked as one")
    func failure() async {
        do {
            try await runTool(shell, ["-c", "echo 'ERROR: no'; echo more; exit 1"], in: folder)
            Issue.record("the failure was not reported")
        } catch {
            #expect("\(error)" == "ERROR: no")
        }
    }

    @Test("cancelling the task stops the program", .timeLimit(.minutes(1)))
    func cancel() async {
        let (shell, folder) = (shell, folder)
        let started = ContinuousClock.now
        let task = Task { try await runTool(shell, ["-c", "exec sleep 30"], in: folder) }
        try? await Task.sleep(for: .milliseconds(200))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    @Test("a program that prints nothing does not hold up another", .timeLimit(.minutes(1)))
    func quietNeighbor() async throws {
        let (shell, folder) = (shell, folder)
        let quiet = Task { try await runTool(shell, ["-c", "exec sleep 8"], in: folder) }
        try await Task.sleep(for: .milliseconds(200))
        let started = ContinuousClock.now
        try await runTool(shell, ["-c", "echo one; sleep 0.2; echo two"], in: folder)
        #expect(ContinuousClock.now - started < .seconds(4))
        quiet.cancel()
        _ = await quiet.result
    }

    @Test("each line comes whole, the last one too when nothing ends it")
    func lines() async throws {
        let lines = Lines()
        try await runTool(shell, ["-c", "printf 'caf\\303'; sleep 0.1; printf '\\251\\n\\ntwo\\rthree'"], in: folder) { lines.add($0) }
        #expect(lines.all == ["caf\u{E9}", "two", "three"])
    }
}

private final class Lines: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [String] = []
    var all: [String] { lock.withLock { kept } }
    func add(_ line: String) { lock.withLock { kept.append(line) } }
}
