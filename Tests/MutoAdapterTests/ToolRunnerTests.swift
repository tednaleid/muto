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
}
