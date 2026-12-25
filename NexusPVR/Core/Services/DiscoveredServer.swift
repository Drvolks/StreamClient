//
//  DiscoveredServer.swift
//  PVR Client
//
//  A server found on the local network
//

import Foundation

nonisolated struct DiscoveredServer: Identifiable, Equatable {
    var id: String { host }
    let host: String
    var name = Brand.serverName
    /// The credentials that were typed don't work on it.
    var needsCredentials = false
}
