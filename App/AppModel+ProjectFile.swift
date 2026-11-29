// ABOUTME: Saving the edit as a project file and opening one, with the source it names.
// ABOUTME: Core reads and writes the file's text; this finds the files, asks where to save, and reports problems.

import AppKit
import MutoCore
import UniformTypeIdentifiers

struct ProjectFileProblems: Error, CustomStringConvertible {
    var file: String
    var problems: [Problem]
    var description: String { problems.map { "\(file): \($0.keyPath): \($0.message)" }.joined(separator: "\n") }
}

struct ProjectFileUnusable: Error, CustomStringConvertible {
    var description: String
}

extension AppModel {
    static var projectFileTypes: [UTType] { UTType(filenameExtension: projectFileExtension).map { [$0] } ?? [] }

    /// Opens the source a project file names, with the file's edit. Nothing that is open changes unless both can be used.
    func openProject(at url: URL) async throws {
        let name = url.lastPathComponent
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw ProjectFileUnusable(description: "Cannot read \(name)")
        }
        let decoded: (file: ProjectFile, warnings: [Problem])
        do {
            decoded = try decodeProjectFile(text)
        } catch {
            throw ProjectFileProblems(file: name, problems: error.problems)
        }
        guard let source = decoded.file.source else {
            throw ProjectFileUnusable(description: "\(name) names no source, so there is nothing to open")
        }
        let sourceFile = sourceURL(named: source, inProjectFileAt: url)
        guard FileManager.default.fileExists(atPath: sourceFile.path) else {
            throw ProjectFileUnusable(description: "\(name) names the source \(source), and there is no file at \(sourceFile.path)")
        }
        try await open(sourceFile, editing: decoded.file.project) { info in
            let errors = validate(decoded.file.project, source: info, timing: .gif).filter { $0.severity == .error }
            guard errors.isEmpty else { throw ProjectFileProblems(file: name, problems: errors) }
        }
        projectFile = url
        // A project holds its own captions, so the subtitles beside the source are not offered again.
        subtitleOffer = nil
        notice = decoded.warnings.isEmpty ? nil : Notice(kind: .warning, text: ProjectFileProblems(file: name, problems: decoded.warnings).description)
    }

    /// Writes the edit as a project file at `url`, replacing any file there. The caller has confirmed the destination,
    /// or it is the file the edit was opened from or last saved to.
    func saveProject(to url: URL) throws {
        guard let source, let project else { return }
        let file = ProjectFile(source: sourceName(of: source.url, inProjectFileAt: url), project: project)
        try Data(encodeProjectFile(file).utf8).write(to: url, options: .atomic)
        projectFile = url
        keptProject = project
    }

    /// Saves to the file the edit was opened from or last saved to, and asks for a destination when there is none.
    func saveProject() {
        guard let projectFile else { return chooseProjectDestination() }
        save(to: projectFile)
    }

    private func save(to url: URL) {
        do {
            try saveProject(to: url)
            errorMessage = nil
        } catch {
            errorMessage = "Saving the project failed: \(Self.words(for: error))"
        }
    }

    func saveProject(toPath path: String, overwrite: Bool) throws {
        if FileManager.default.fileExists(atPath: path), !overwrite {
            throw ExportDestinationExists(path: path)
        }
        try saveProject(to: URL(fileURLWithPath: path))
    }

    /// Asks where to save the project, offering the file it was opened from or last saved to, or one beside the source.
    func chooseProjectDestination() {
        guard let source else { return }
        let suggestion = projectFile ?? defaultProjectFileURL(forSource: source.url)
        let panel = NSSavePanel()
        panel.allowedContentTypes = Self.projectFileTypes
        panel.directoryURL = suggestion.deletingLastPathComponent()
        panel.nameFieldStringValue = suggestion.lastPathComponent
        guard panel.runModal() == .OK, let url = panel.url else { return }
        save(to: url)
    }
}
