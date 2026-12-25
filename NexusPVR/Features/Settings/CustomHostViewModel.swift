//
//  CustomHostViewModel.swift
//  PVR Client
//
//  Edits the optional second address of the server, without unlinking it: both
//  addresses reach the same server, so the session is kept
//

import Foundation
import Combine

@MainActor
final class CustomHostViewModel: ObservableObject {
    @Published var host = ""
    @Published var mode: CustomHostMode = .cellularOnly
    @Published var wiFiSSID = ""
    @Published private(set) var error: String?

    var hasHost: Bool { !trimmedHost.isEmpty }
    private var trimmedHost: String { host.trimmingCharacters(in: .whitespacesAndNewlines) }

    func load(from config: ServerConfig) {
        host = config.customHost
        mode = config.customHostMode
        wiFiSSID = config.customHostWiFiSSID
        error = nil
    }

    func apply(to client: PVRClient) {
        // On an error, keep the last working address: a broken one would
        // silently break every request on the route it covers.
        error = ServerConfig.customHostValidationError(host)
        guard error == nil else { return }
        host = trimmedHost

        let current = client.config
        guard host != current.customHost || mode != current.customHostMode
            || !wiFiSSID.utf8.elementsEqual(current.customHostWiFiSSID.utf8) else { return }
        client.updateCustomHost(host, mode: mode, wiFiSSID: wiFiSSID)
        client.config.save()
    }
}
