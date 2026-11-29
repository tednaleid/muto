// ABOUTME: Maps dev server requests to calls on the DevHTTPSurface and builds the responses.
// ABOUTME: It holds no app logic: every route is a thin translation.

#if DEBUG
import Foundation
import MutoCore

@MainActor
public final class DevRouter {
    private let surface: any DevHTTPSurface

    public init(surface: any DevHTTPSurface) {
        self.surface = surface
    }

    private struct PlanSummary: Encodable {
        var frameCount: Int
        var durationSeconds: Double
        var outputSize: PixelSize
        var loopsForever: Bool
        var frames: [PlannedFrame]?
    }

    public func handle(_ request: HTTPRequest) async -> HTTPResponse {
        // A page in a browser can reach a server on this machine. Its requests carry an origin, and the tools this server is for send none.
        guard request.origin == nil else { return .error(403, "requests from a web page are refused") }
        do {
            return try await route(request)
        } catch let failure as ValidationFailure {
            let messages = failure.problems.map { "\($0.keyPath): \($0.message)" }
            return .error(400, messages.joined(separator: "; "))
        } catch {
            return .error(500, String(describing: error))
        }
    }

    private func route(_ request: HTTPRequest) async throws -> HTTPResponse {
        switch request.method {
        case "GET": try read(request)
        case "POST": try await act(request)
        default: notFound(request)
        }
    }

    private func read(_ request: HTTPRequest) throws -> HTTPResponse {
        switch request.path {
        case "/state":
            return .json(surface.state())
        case "/project":
            guard let project = surface.project() else { return noSource }
            return .json(project)
        case "/plan":
            guard let plan = try surface.plan() else { return noSource }
            return .json(PlanSummary(
                frameCount: plan.frames.count, durationSeconds: plan.duration.seconds, outputSize: plan.outputSize,
                loopsForever: plan.loopsForever, frames: request.query["frames"] == "1" ? plan.frames : nil
            ))
        case "/screenshot":
            guard let png = surface.screenshotPNG() else { return .error(404, "no window to capture") }
            return .png(png)
        default:
            return notFound(request)
        }
    }

    private func act(_ request: HTTPRequest) async throws -> HTTPResponse {
        switch request.path {
        case "/open":
            try await surface.open(path: request.bodyText)
            return .json(surface.state())
        case "/action":
            return action(request.bodyText)
        case "/play":
            surface.setPlaying(true)
            return .ok
        case "/pause":
            surface.setPlaying(false)
            return .ok
        case "/export":
            try await surface.export(toPath: request.bodyText, overwrite: request.query["overwrite"] == "1")
            return .ok
        case "/tool":
            let name = request.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
            return surface.setTool(name) ? .json(surface.state()) : .error(400, "no tool is named '\(name)'")
        case "/save-project":
            try surface.saveProject(toPath: request.bodyText, overwrite: request.query["overwrite"] == "1")
            return .ok
        default:
            return await input(request)
        }
    }

    /// Keyboard and pointer input for the window. Text is checked whole before any of it is sent.
    private func input(_ request: HTTPRequest) async -> HTTPResponse {
        let text = request.bodyText
        let inputs: [DevInput]?
        switch request.path {
        case "/key":
            inputs = DevKey(text).map { [.key($0)] }
        case "/type":
            let keys = text.compactMap(DevKey.init(typing:))
            inputs = keys.count == text.count && !keys.isEmpty ? keys.map(DevInput.key) : nil
        case "/click":
            inputs = DevInput(click: text).map { [$0] }
        case "/drag":
            inputs = DevInput(drag: text).map { [$0] }
        default:
            return notFound(request)
        }
        guard let inputs else { return .error(400, "cannot read '\(text)' as input for \(request.path)") }
        for input in inputs {
            guard await surface.send(input) else { return .error(409, "the window is not in front, so input would be dropped; run `just inspect-front` first") }
        }
        return .json(surface.state())
    }

    private func notFound(_ request: HTTPRequest) -> HTTPResponse {
        .error(404, "no route for \(request.method) \(request.path)")
    }

    private var noSource: HTTPResponse { .error(409, "no source is open") }

    /// The body is an action name, optionally followed by numbers: `trim-start 2.5`, `segment-end 1 4`.
    private func action(_ text: String) -> HTTPResponse {
        let parts = text.split(separator: " ")
        guard let name = parts.first else { return .error(400, "write an action as: name [value ...]") }
        var values: [Double] = []
        for part in parts.dropFirst() {
            guard let value = Double(part) else { return .error(400, "'\(part)' is not a number") }
            values.append(value)
        }
        guard let action = EditorAction(name: String(name), values: values) else {
            return .error(400, "unknown action '\(text)'")
        }
        guard surface.perform(action) else { return noSource }
        return .json(surface.state())
    }
}
#endif
