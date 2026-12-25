//
//  EnvironmentSettings+Polling.swift
//  PVR Client
//
//  How often to ask the server for its address (#112)
//

import Foundation

nonisolated extension EnvironmentSettings {
    /// The data only changes when Dispatcharr restarts.
    static let refreshInterval: Duration = .seconds(30)

    /// Dispatcharr only looks its public IP up when first asked, which takes a
    /// couple of seconds. These retries cover the first `refreshInterval`,
    /// rather than leaving "Looking up…" on screen for all of it.
    static let pendingRetryDelays: [Duration] = [2, 3, 5, 8, 12].map { .seconds($0) }

    /// The server is still working on it. No address counts even without the
    /// pending flag, which an older Dispatcharr may omit.
    var isAwaitingLookup: Bool {
        ipLookupEnabled && (ipLookupPending || publicIP == nil)
    }
}
