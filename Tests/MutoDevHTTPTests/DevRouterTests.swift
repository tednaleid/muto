// ABOUTME: Tests for the dev server's request parsing and its routes, against a fake surface.
// ABOUTME: No socket is opened: requests are values handed straight to the router.

import Foundation
import MutoCore
import MutoDevHTTP
import Testing

private func json(_ response: HTTPResponse) throws -> [String: Any] {
    try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
}

@Suite("HTTP request parsing")
struct HTTPRequestParsingTests {
    @Test("a GET line gives the method, path and query")
    func get() {
        let request = HTTPRequest.parse(Data("GET /plan?frames=1 HTTP/1.1\r\nHost: localhost\r\n\r\n".utf8))
        #expect(request == HTTPRequest(method: "GET", path: "/plan", query: ["frames": "1"]))
    }

    @Test("a POST carries its body")
    func post() {
        let request = HTTPRequest.parse(Data("POST /action HTTP/1.1\r\nContent-Length: 14\r\n\r\ntrim-start 2.5".utf8))
        #expect(request?.path == "/action")
        #expect(request?.bodyText == "trim-start 2.5")
    }

    @Test("a request is not parsed until the header and the whole body have arrived")
    func incomplete() {
        #expect(HTTPRequest.parse(Data("POST /action HTTP/1.1\r\nContent-Le".utf8)) == nil)
        #expect(HTTPRequest.parse(Data("POST /action HTTP/1.1\r\nContent-Length: 14\r\n\r\ntrim".utf8)) == nil)
    }

    @Test("a length that is missing its value or is below zero is read as no body, and the origin a browser sends is kept")
    func oddHeaders() {
        #expect(HTTPRequest.parse(Data("POST /play HTTP/1.1\r\nContent-Length:\r\n\r\n".utf8))?.body.isEmpty == true)
        #expect(HTTPRequest.parse(Data("POST /play HTTP/1.1\r\nContent-Length: -1\r\n\r\nabc".utf8))?.body.isEmpty == true)
        #expect(HTTPRequest.parse(Data("POST /play HTTP/1.1\r\nOrigin: https://example.com\r\n\r\n".utf8))?.origin == "https://example.com")
        #expect(HTTPRequest.parse(Data("GET /state HTTP/1.1\r\nHost: localhost\r\n\r\n".utf8))?.origin == nil)
    }

    @Test("a response is serialised with its status, type and length")
    func response() {
        let text = String(bytes: HTTPResponse.error(404, "nope").serialized(), encoding: .utf8) ?? ""
        #expect(text.hasPrefix("HTTP/1.1 404 Not Found\r\n"))
        #expect(text.contains("Content-Type: application/json\r\n"))
        #expect(text.hasSuffix("\r\n\r\n{\"error\":\"nope\"}"))
    }
}

@Suite("Dev routes")
@MainActor
struct DevRouterTests {
    private let surface = FakeSurface()
    private var router: DevRouter { DevRouter(surface: surface) }

    private func post(_ path: String, _ body: String = "", query: [String: String] = [:]) async -> HTTPResponse {
        await router.handle(HTTPRequest(method: "POST", path: path, query: query, body: Data(body.utf8)))
    }

    private func get(_ path: String, query: [String: String] = [:]) async -> HTTPResponse {
        await router.handle(HTTPRequest(method: "GET", path: path, query: query))
    }

    @Test("state is returned as JSON")
    func state() async throws {
        let body = try json(await get("/state"))
        #expect(body["sourcePath"] as? String == "/clips/demo.mp4")
        #expect(body["playheadSeconds"] as? Double == 1.5)
        #expect(body["canUndo"] as? Bool == true)
    }

    @Test("the plan is summarised, with its frames only on request")
    func plan() async throws {
        let summary = try json(await get("/plan"))
        #expect(summary["frameCount"] as? Int == 2)
        #expect(summary["durationSeconds"] as? Double == 0.1)
        #expect(summary["frames"] == nil)
        let full = try json(await get("/plan", query: ["frames": "1"]))
        #expect((full["frames"] as? [Any])?.count == 2)
    }

    @Test("an action is performed on the surface and the new state returned")
    func action() async throws {
        let response = await post("/action", "trim-start 2.5")
        #expect(response.status == 200)
        #expect(surface.performed == [.setTrimStart(Time(seconds: 2.5))])
        #expect(try json(response)["sourcePath"] != nil)
    }

    @Test("an action may carry several values")
    func actionWithTwoValues() async {
        #expect(await post("/action", "segment-end 1 4.5").status == 200)
        #expect(surface.performed == [.setSegmentEnd(index: 1, Time(seconds: 4.5))])
    }

    @Test("an unknown action, or a value that is not a number, is a bad request")
    func badAction() async {
        #expect(await post("/action", "explode").status == 400)
        #expect(await post("/action", "trim-start soon").status == 400)
        #expect(await post("/action", "segment-end 1 later").status == 400)
        #expect(surface.performed.isEmpty)
    }

    @Test("routes that need a source report a conflict when none is open")
    func noSource() async {
        surface.hasSource = false
        #expect(await post("/action", "undo").status == 409)
        #expect(await get("/project").status == 409)
        #expect(await get("/plan").status == 409)
    }

    @Test("open, play, pause and export are passed to the surface")
    func commands() async {
        #expect(await post("/open", "/clips/other.mp4\n").status == 200)
        #expect(await post("/play").status == 200)
        #expect(await post("/pause").status == 200)
        #expect(await post("/export", "/tmp/out.gif", query: ["overwrite": "1"]).status == 200)
        #expect(surface.opened == ["/clips/other.mp4"])
        #expect(surface.playing == [true, false])
        #expect(surface.exported == ["/tmp/out.gif overwrite=true"])
        #expect(await post("/save-project", "/tmp/out.muto").status == 200)
        #expect(surface.savedProjects == ["/tmp/out.muto overwrite=false"])
        #expect(await post("/tool", "zoom\n").status == 200)
        #expect(await post("/tool", "hammer").status == 400)
        #expect(surface.tools == ["zoom", "hammer"])
    }

    @Test("a request a web page makes is refused, so that no page in a browser can drive the app")
    func fromBrowser() async {
        let request = HTTPRequest(method: "POST", path: "/export", body: Data("/tmp/out.gif".utf8), origin: "https://example.com")
        #expect(await router.handle(request).status == 403)
        #expect(surface.exported.isEmpty)
    }

    @Test("a failure on the surface becomes a server error carrying its message")
    func failure() async throws {
        surface.failure = FakeFailure(description: "cannot read the file")
        let response = await post("/open", "/missing.mp4")
        #expect(response.status == 500)
        #expect(try json(response)["error"] as? String == "cannot read the file")
    }

    @Test("the screenshot is returned as PNG, or not found when there is no window")
    func screenshot() async {
        #expect(await get("/screenshot").status == 404)
        surface.screenshot = Data([0x89, 0x50, 0x4E, 0x47])
        let response = await get("/screenshot")
        #expect(response.contentType == "image/png")
        #expect(response.body == Data([0x89, 0x50, 0x4E, 0x47]))
    }

    @Test("an unknown path is not found")
    func unknownPath() async {
        #expect(await get("/nowhere").status == 404)
    }
}
