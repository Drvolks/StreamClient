//
//  SetupViewModel.swift
//  PVR Client
//
//  Start screen: credentials, then the servers found on the local network
//

import Combine
import Foundation

@MainActor
final class SetupViewModel: ObservableObject {
    @Published var credentials = ServerConfig(pin: Brand.defaultPIN)
    @Published var usesApiKey = false
    @Published private(set) var servers: [DiscoveredServer] = []
    @Published private(set) var isScanning = false
    /// The servers show instead of the form.
    @Published private(set) var hasScanned = false

    private let candidates: () -> [String]
    private let probe: (ServerConfig) -> @Sendable (String) async -> DiscoveredServer?

    init(
        candidates: @escaping () -> [String] = LocalNetworkAddress.neighbors,
        probe: @escaping (ServerConfig) -> @Sendable (String) async -> DiscoveredServer? = { ServerProbe(config: $0).server }
    ) {
        self.candidates = candidates
        self.probe = probe
    }

    var canScan: Bool {
        if Brand.authType == .pin { return credentials.pin.nonBlank != nil }
        return usesApiKey ? !credentials.apiKey.isEmpty : !credentials.username.isEmpty && !credentials.password.isEmpty
    }

    var config: ServerConfig { credentials.withCredentials(usingApiKey: usesApiKey) }

    func config(for server: DiscoveredServer) -> ServerConfig {
        var config = config
        config.host = server.host
        config.port = Brand.defaultPort
        return config
    }

    /// Tries every address of the local network, 50 at a time.
    func scan() async {
        guard !isScanning else { return }
        hasScanned = true
        isScanning = true
        defer { isScanning = false }
        let isDemo = config.isDemoMode || config.pin.lowercased() == "demo"
        servers = isDemo ? [DiscoveredServer(host: "demo", name: "Demo Server")] : []

        let probe = probe(config)
        await withTaskGroup(of: DiscoveredServer?.self) { group in
            var hosts = candidates().makeIterator()
            func probeNext() {
                guard !Task.isCancelled, let host = hosts.next() else { return }
                group.addTask { await probe(host) }
            }
            for _ in 0..<50 { probeNext() }
            for await server in group {
                if let server { servers.append(server) }
                probeNext()
            }
        }
    }
}
