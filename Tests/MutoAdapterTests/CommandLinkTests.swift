// ABOUTME: Contract tests for linking the muto command into a folder of commands, against real folders and links.
// ABOUTME: They cover what is made, what is replaced, and what is left alone because Muto did not put it there.

import Foundation
import MutoAdapters
import Testing

@Suite("Command link")
struct CommandLinkTests {
    /// A home folder with nothing in it, and an app in it that holds the command.
    private let home = FileManager.default.temporaryDirectory.appendingPathComponent("muto-link-\(UUID().uuidString)")
    private var bin: URL { home.appendingPathComponent(".local/bin") }
    private var link: URL { bin.appendingPathComponent("muto") }

    private func command(inApp name: String) throws -> URL {
        let command = home.appendingPathComponent("\(name).app/Contents/Helpers/muto")
        try FileManager.default.createDirectory(at: command.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("tool".utf8).write(to: command)
        return command
    }

    private func destination() throws -> String {
        try FileManager.default.destinationOfSymbolicLink(atPath: link.path)
    }

    @Test("the folder is made when it is missing, and linking again changes nothing")
    func makesLink() throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let command = try command(inApp: "Muto")
        #expect(try linkCommand(command, into: bin) == link)
        #expect(try destination() == command.path)
        #expect(try linkCommand(command, into: bin) == link)
        #expect(try String(contentsOf: link, encoding: .utf8) == "tool")
    }

    @Test("a link to the command in another copy of the app is replaced, whether that copy is there or not")
    func replacesOwnLink() throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let old = try command(inApp: "Old"), command = try command(inApp: "Muto")
        try linkCommand(old, into: bin)
        try FileManager.default.removeItem(at: home.appendingPathComponent("Old.app"))
        try linkCommand(command, into: bin)
        #expect(try destination() == command.path)
    }

    @Test("a file, or a link to anything else, is left alone")
    func leavesOthers() throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let command = try command(inApp: "Muto")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: link)
        #expect(throws: CommandLinkError.taken(link)) { try linkCommand(command, into: bin) }
        #expect(try String(contentsOf: link, encoding: .utf8) == "mine")
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "/opt/other/muto")
        #expect(throws: CommandLinkError.taken(link)) { try linkCommand(command, into: bin) }
        #expect(try destination() == "/opt/other/muto")
    }

    @Test("an app that is not in a lasting place is not linked to")
    func needsLastingPlace() throws {
        defer { try? FileManager.default.removeItem(at: home) }
        for place in ["/private/var/folders/x/T/AppTranslocation/1/d", "/Volumes/Muto"] {
            let command = URL(fileURLWithPath: "\(place)/Muto.app/Contents/Helpers/muto")
            #expect(throws: CommandLinkError.appMayMove) { try linkCommand(command, into: bin) }
        }
        #expect(!FileManager.default.fileExists(atPath: bin.path))
    }
}
