//
//  DispatcherClient+Server.swift
//  DispatcherPVR
//
//  Server status, environment, catch-up sessions and M3U accounts
//

import Foundation

extension DispatcherClient {
    func getProxyStatus() async throws -> ProxyStatusResponse {
        guard !config.isDemoMode, !useOutputEndpoints else { return ProxyStatusResponse(count: 0, channels: []) }
        return try await authenticatedRequest(connection.url("/proxy/ts/status"))
    }

    /// Switching a stream is an admin action, so it's hidden for read-only and
    /// output-only (Streamer) users.
    func canSwitchStreams(userLevel: Int) -> Bool {
        userLevel >= 10 && !useOutputEndpoints && !config.isDemoMode
    }

    // MARK: - Catch-up (#119)

    /// The server refuses with 400 (bad `start`, or no catch-up streams), 403
    /// (network or channel access), 404 (unknown channel) or 503.
    func startCatchupSession(channelUuid: String, start: Date) async throws -> (url: URL, id: String) {
        guard !config.isDemoMode, !useOutputEndpoints else { throw PVRClientError.invalidResponse }
        let body = try JSONEncoder().encode(["channel_uuid": channelUuid, "start": start.ISO8601Format()])
        let session: CatchupSession = try await authenticatedRequest(
            connection.url("/api/catchup/sessions/"), method: "POST", body: body
        )
        guard let url = connection.url(session.playbackUrl) else { throw URLError(.badURL) }
        return (url, session.sessionId)
    }

    func endCatchupSession(_ sessionId: String) async {
        guard !config.isDemoMode, !useOutputEndpoints else { return }
        try? await authenticatedDelete(connection.url("/api/catchup/sessions/\(sessionId)/"))
    }

    // MARK: - Environment (#112)

    /// Fetches the server's environment diagnostics from
    /// `GET /api/core/settings/env/`. Returns nil when the client is
    /// running in output-only mode (HDHR / M3U / XC) since the
    /// endpoint requires the JWT-or-API-key auth path that those
    /// deployments don't expose. The local mock fixture does expose it.
    ///
    /// The endpoint is what powers the "Public IP" panel in the
    /// Dispatcharr web UI sidebar; the iOS / tvOS / macOS client
    /// surfaces the same values in Settings → Server.
    func getEnvironmentSettings() async throws -> EnvironmentSettings? {
        guard !config.isDemoMode || config.isMockServer, !useOutputEndpoints else { return nil }
        return try await authenticatedRequest(connection.url("/api/core/settings/env/"))
    }

    // MARK: - M3U Accounts

    func getM3UAccounts() async throws -> [M3UAccount] {
        guard !config.isDemoMode, !useOutputEndpoints else { return [] }
        let accounts: [M3UAccount] = try await fetchAllPages(connection.url("/api/m3u/accounts/"))
        m3uProfileNameCache = Dictionary(accounts.flatMap(\.profiles).map { ($0.id, $0.name) },
                                         uniquingKeysWith: { _, latest in latest })
        return accounts
    }

    /// Resolves an M3U profile ID to its display name using the cache populated by `getM3UAccounts()`.
    func m3uProfileName(forId id: Int) -> String? {
        m3uProfileNameCache[id]
    }

    /// Ensures the profile-name cache is populated, fetching M3U accounts if needed.
    func ensureM3UProfileNamesLoaded() async {
        guard m3uProfileNameCache.isEmpty else { return }
        _ = try? await getM3UAccounts()
    }
}
