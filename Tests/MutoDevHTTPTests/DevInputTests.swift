// ABOUTME: Tests for the dev server's input routes: key presses, typed text, clicks and drags.
// ABOUTME: They assert how request text becomes input for the surface, against the recording fake.

import Foundation
import MutoDevHTTP
import Testing

@Suite("Dev input routes")
@MainActor
struct DevInputTests {
    private let surface = FakeSurface()

    private func post(_ path: String, _ body: String) async -> HTTPResponse {
        await DevRouter(surface: surface).handle(HTTPRequest(method: "POST", path: path, body: Data(body.utf8)))
    }

    @Test("a key is named, with its modifiers joined by plus signs")
    func key() async {
        #expect(await post("/key", "cmd+shift+z").status == 200)
        #expect(await post("/key", "delete\n").status == 200)
        #expect(surface.sent == [
            .key(DevKey(code: 6, modifiers: [.cmd, .shift])),
            .key(DevKey(code: 51))
        ])
    }

    @Test("an unknown key or modifier is a bad request")
    func badKey() async {
        #expect(await post("/key", "hyper+z").status == 400)
        #expect(await post("/key", "f19").status == 400)
        #expect(await post("/key", "").status == 400)
        #expect(surface.sent.isEmpty)
    }

    @Test("typed text is sent as one key for each character")
    func text() async {
        #expect(await post("/type", "64").status == 200)
        #expect(surface.sent == [.key(DevKey(code: 22)), .key(DevKey(code: 21))])
    }

    @Test("text with a character that has no key is a bad request, and nothing is sent")
    func badText() async {
        #expect(await post("/type", "6\u{00D7}4").status == 400)
        #expect(surface.sent.isEmpty)
    }

    @Test("a click has a point, and may have a count and modifiers")
    func click() async {
        #expect(await post("/click", "120 40.5").status == 200)
        #expect(await post("/click", "120 40.5 2 cmd").status == 200)
        #expect(surface.sent == [
            .click(DevPoint(x: 120, y: 40.5), count: 1, modifiers: []),
            .click(DevPoint(x: 120, y: 40.5), count: 2, modifiers: [.cmd])
        ])
    }

    @Test("a drag has two points, and may have seconds to hold before release and modifiers")
    func drag() async {
        #expect(await post("/drag", "10 20 300 20").status == 200)
        #expect(await post("/drag", "10 20 300 20 1.5 shift").status == 200)
        #expect(surface.sent == [
            .drag(from: DevPoint(x: 10, y: 20), to: DevPoint(x: 300, y: 20), holdSeconds: 0, modifiers: []),
            .drag(from: DevPoint(x: 10, y: 20), to: DevPoint(x: 300, y: 20), holdSeconds: 1.5, modifiers: [.shift])
        ])
    }

    @Test("a click or drag with the wrong numbers is a bad request")
    func badPointer() async {
        #expect(await post("/click", "120").status == 400)
        #expect(await post("/click", "120 forty").status == 400)
        #expect(await post("/drag", "10 20 300").status == 400)
        #expect(await post("/click", "120 40 2 hyper").status == 400)
        #expect(surface.sent.isEmpty)
    }

    @Test("input is a conflict when the window is not in front to receive it")
    func notInFront() async {
        surface.isInFront = false
        #expect(await post("/key", "space").status == 409)
    }

    @Test("input answers with the state that follows it")
    func answersWithState() async throws {
        let response = await post("/key", "space")
        let body = try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
        #expect(body["sourcePath"] != nil)
    }
}
