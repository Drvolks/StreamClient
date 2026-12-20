//
//  FakeNextPVRServer.swift
//  NexusPVRTests
//
//  A NextPVR server on this machine, for what only shows in the requests the
//  client sends: which live stream it stops, and under which SID.
//

import Foundation
import Network
@testable import NextPVR

/// Answers enough of NextPVR's API to sign in and open live streams. Every
/// sign-in gets a new SID ("sid1", "sid2"…), as on a real server.
@MainActor
final class FakeNextPVRServer {
    /// The `channel.*` requests received, as "method sid", without the polling.
    private(set) var streamRequests: [String] = []
    /// A method whose answer waits for `release()`.
    var heldMethod: String?

    private let listener: NWListener
    private var signIns = 0
    private var held: [NWConnection] = []

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
    }

    /// Starts listening and returns a client set up for this server.
    func start() async throws -> NextPVRClient {
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated {
                connection.start(queue: .main)
                self?.receive(on: connection, Data())
            }
        }
        let port: UInt16 = try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: .main)
        }
        return NextPVRClient(
            config: ServerConfig(host: "127.0.0.1", port: Int(port), pin: "0000", useHTTPS: false),
            networkEventLogger: NetworkEventLog()
        )
    }

    func stop() {
        listener.cancel()
    }

    /// Answers the requests held back by `heldMethod`.
    func release() {
        heldMethod = nil
        held.forEach { respond(#"<rsp stat="ok"/>"#, on: $0) }
        held = []
    }

    private func receive(on connection: NWConnection, _ received: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                let request = received + (data ?? Data())
                if request.range(of: Data("\r\n\r\n".utf8)) != nil {
                    self?.answer(request, on: connection)
                } else if isComplete || error != nil {
                    connection.cancel()
                } else {
                    self?.receive(on: connection, request)
                }
            }
        }
    }

    private func answer(_ request: Data, on connection: NWConnection) {
        // "GET /service?method=channel.stream.start&sid=sid1 HTTP/1.1"
        let line = String(decoding: request, as: UTF8.self).prefix { $0 != "\r\n" }
        let target = line.split(separator: " ").dropFirst().first.map(String.init) ?? ""
        let items = URLComponents(string: target)?.queryItems ?? []
        func value(_ name: String) -> String { items.first { $0.name == name }?.value ?? "" }
        let method = value("method")

        switch method {
        case "session.initiate":
            signIns += 1
            respond(#"{"sid":"sid\#(signIns)","salt":"salt","stat":"ok"}"#, on: connection)
        case "session.login":
            respond(#"{"stat":"ok"}"#, on: connection)
        case "channel.stream.info":
            respond("<map><stream_duration>60000</stream_duration><stream_length>30000000</stream_length><complete>false</complete></map>", on: connection)
        case "channel.transcode.status":
            respond(#"<rsp stat="ok"><percentage>100</percentage><final>true</final></rsp>"#, on: connection)
        default:
            if method.hasPrefix("channel.") { streamRequests.append("\(method) \(value("sid"))") }
            if method == heldMethod {
                held.append(connection)
            } else {
                respond(#"<rsp stat="ok"/>"#, on: connection)
            }
        }
    }

    private func respond(_ body: String, on connection: NWConnection) {
        let response = "HTTP/1.1 200 OK\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
    }
}
