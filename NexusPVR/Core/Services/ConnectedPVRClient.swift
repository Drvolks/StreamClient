//
//  ConnectedPVRClient.swift
//  PVR Client
//
//  A client that talks to its server through a `PVRConnection`
//

import Foundation

@MainActor
protocol ConnectedPVRClient: PVRClientProtocol {
    var connection: PVRConnection { get }
}

extension ConnectedPVRClient {
    var config: ServerConfig { connection.config }
    var baseURL: String { connection.baseURL }
    var isConfigured: Bool { config.isConfigured }

    /// Applies a custom host change without dropping the session: both
    /// addresses reach the same server, so the current credentials stay valid.
    func updateCustomHost(_ host: String, mode: CustomHostMode, wiFiSSID: String? = nil) {
        connection.config.customHost = host
        connection.config.customHostMode = mode
        if let wiFiSSID { connection.config.customHostWiFiSSID = wiFiSSID }
    }

    /// Takes over the server configured on another device, through iCloud. Not
    /// right after an unlink here: the removal notification can bring a stale
    /// config back from the sync queue.
    func adoptSyncedConfig() {
        guard isConfigured, !ServerConfig.wasExplicitlyUnlinked, !ServerConfigSyncGate.isSuspended else { return }
        let synced = ServerConfig.load()
        guard synced.isConfigured, synced != config else { return }
        if synced.hasSameServer(as: config) {
            updateCustomHost(synced.customHost, mode: synced.customHostMode, wiFiSSID: synced.customHostWiFiSSID)
        } else {
            updateConfig(synced)
        }
    }
}
