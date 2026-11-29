// ABOUTME: The small part of HTTP/1.1 the dev server speaks: one request, one response, then close.
// ABOUTME: Parsing and serialising are pure, so they are tested without a socket.

#if DEBUG
import Foundation

public struct HTTPRequest: Equatable, Sendable {
    public var method: String
    public var path: String
    public var query: [String: String]
    public var body: Data
    /// The Origin header, which a web browser sends with a request a page makes and command-line tools do not.
    public var origin: String?

    public init(method: String, path: String, query: [String: String] = [:], body: Data = Data(), origin: String? = nil) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
        self.origin = origin
    }

    public var bodyText: String {
        (String(bytes: body, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Returns nil until the header and the whole body have arrived.
    public static func parse(_ data: Data) -> HTTPRequest? {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerEnd = data.range(of: separator),
              let header = String(bytes: data[..<headerEnd.lowerBound], encoding: .utf8) else { return nil }
        let lines = header.components(separatedBy: "\r\n")
        let requestLine = lines[0].split(separator: " ")
        guard requestLine.count >= 2 else { return nil }
        func value(of name: String) -> String? {
            lines.dropFirst().first { $0.lowercased().hasPrefix(name + ":") }
                .map { $0.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces) }
        }
        // A length that cannot be read, or is below zero, is taken as no body.
        let contentLength = max(0, value(of: "content-length").flatMap { Int($0) } ?? 0)
        let body = data[headerEnd.upperBound...]
        guard body.count >= contentLength else { return nil }
        let target = URLComponents(string: String(requestLine[1]))
        let query = Dictionary(
            (target?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last }
        )
        return HTTPRequest(
            method: String(requestLine[0]), path: target?.path ?? String(requestLine[1]), query: query,
            body: Data(body.prefix(contentLength)), origin: value(of: "origin")
        )
    }
}

public struct HTTPResponse: Equatable, Sendable {
    public var status: Int
    public var contentType: String
    public var body: Data

    public static func json(_ value: some Encodable, status: Int = 200) -> HTTPResponse {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let body = (try? encoder.encode(value)) ?? Data("{}".utf8)
        return HTTPResponse(status: status, contentType: "application/json", body: body)
    }

    public static let ok = json(["ok": true])

    public static func error(_ status: Int, _ message: String) -> HTTPResponse {
        json(["error": message], status: status)
    }

    public static func png(_ data: Data) -> HTTPResponse {
        HTTPResponse(status: 200, contentType: "image/png", body: data)
    }

    public func serialized() -> Data {
        let reasons = [200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 409: "Conflict", 500: "Internal Server Error"]
        var data = Data("""
        HTTP/1.1 \(status) \(reasons[status] ?? "Status")\r
        Content-Type: \(contentType)\r
        Content-Length: \(body.count)\r
        Connection: close\r
        \r

        """.utf8)
        data.append(body)
        return data
    }
}
#endif
