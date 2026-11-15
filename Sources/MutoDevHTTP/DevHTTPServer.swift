// ABOUTME: The debug-only HTTP server: accepts loopback connections and hands requests to the router.
// ABOUTME: Compiled only in debug builds, and started only when the app is launched with --dev.

#if DEBUG
import Foundation
import Network

public final class DevHTTPServer: Sendable {
    public static let defaultPort: UInt16 = 9876
    private static let maximumRequestBytes = 1 << 20

    private let listener: NWListener
    private let router: DevRouter
    private let queue = DispatchQueue(label: "muto.devhttp")

    @MainActor
    public init(surface: any DevHTTPSurface, port: UInt16 = DevHTTPServer.defaultPort) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!)
        parameters.allowLocalEndpointReuse = true
        listener = try NWListener(using: parameters)
        router = DevRouter(surface: surface)
    }

    public func start() {
        listener.newConnectionHandler = { [self] connection in
            connection.start(queue: queue)
            receive(on: connection, buffered: Data())
        }
        listener.start(queue: queue)
    }

    public func stop() {
        listener.cancel()
    }

    private func receive(on connection: NWConnection, buffered: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [self] chunk, _, isComplete, error in
            var data = buffered
            data.append(chunk ?? Data())
            if let request = HTTPRequest.parse(data) {
                respond(to: request, on: connection)
            } else if isComplete || error != nil || data.count > Self.maximumRequestBytes {
                connection.cancel()
            } else {
                receive(on: connection, buffered: data)
            }
        }
    }

    private func respond(to request: HTTPRequest, on connection: NWConnection) {
        Task { @MainActor in
            let response = await router.handle(request)
            connection.send(content: response.serialized(), completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }
}
#endif
