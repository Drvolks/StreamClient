//
//  ServerConfigViewModel.swift
//  PVR Client
//
//  The server form: address and credentials being edited
//

import Combine
import Foundation

@MainActor
final class ServerConfigViewModel: ObservableObject {
    @Published var config: ServerConfig
    /// The whole address: scheme, host, port and path.
    @Published var url: String
    @Published var usesApiKey: Bool
    @Published var error: String?
    @Published private(set) var isConnecting = false

    init(config: ServerConfig) {
        self.config = config
        url = config.editableURL
        usesApiKey = !config.apiKey.isEmpty
    }

    var canSave: Bool { !isConnecting && (url.nonBlank != nil || config.isDemoMode) }

    /// Saves the server and signs in; false when that failed, with `error` set.
    func save(client: any PVRClientProtocol, persist: (ServerConfig) -> Void = { $0.save() }) async -> Bool {
        var edited = Brand.authType == .pin ? config : config.withCredentials(usingApiKey: usesApiKey)
        edited.host = url.trimmingCharacters(in: .whitespacesAndNewlines)
        edited.port = nil
        if let scheme = ServerAddress(url).scheme { edited.useHTTPS = scheme == "https" }
        config = edited
        guard config.isConfigured else { return false }

        isConnecting = true
        error = nil
        defer { isConnecting = false }
        client.updateConfig(config)
        // Persist before connecting. Saving only on success means a corrected
        // address is thrown away whenever the connect fails, so a bad host can
        // never be fixed without a working round trip to it.
        persist(config)
        do {
            try await client.authenticate()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}
