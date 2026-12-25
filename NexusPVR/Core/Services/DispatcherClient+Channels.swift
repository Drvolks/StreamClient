//
//  DispatcherClient+Channels.swift
//  DispatcherPVR
//
//  Channels, profiles, groups and the streams behind them
//

import Foundation

extension DispatcherClient {
    func getChannels() async throws -> [Channel] {
        guard !config.isDemoMode else { return DemoDataProvider.channels }
        if useOutputEndpoints {
            return hasXCCredentials ? try await getChannelsFromXC() : try await getChannelsFromM3U()
        }
        // Request large page to minimize pagination round-trips
        return try await loadChannels(from: "/api/channels/channels/?page_size=10000", kind: "channels")
    }

    func getChannelSummary(profileId: Int? = nil) async throws -> [Channel] {
        guard !config.isDemoMode else { return DemoDataProvider.channels }
        if useOutputEndpoints { return try await getChannels() }
        let profile = profileId.map { "&channel_profile_id=\($0)" } ?? ""
        return try await loadChannels(from: "/api/channels/channels/summary/?page_size=10000\(profile)", kind: "channel summaries")
    }

    /// Fetches a channel list and rebuilds the index used for EPG, logo and
    /// stream URL lookups from it.
    private func loadChannels(from path: String, kind: String) async throws -> [Channel] {
        let start = CFAbsoluteTimeGetCurrent()
        let items: [DispatcharrChannel] = try await fetchAllPages(connection.url(path))
        print("[Dispatcharr] Fetched \(items.count) \(kind) in \(milliseconds(since: start))ms")
        channelIndex = DispatcharrChannelIndex(channels: items)

        let resolveStart = CFAbsoluteTimeGetCurrent()
        channelIndex = await channelIndex.addingEPGSources(of: items) { [weak self] epgDataId in
            guard let self else { return nil }
            let epgData: DispatcharrEPGData? = try? await authenticatedRequest(connection.url("/api/epg/epgdata/\(epgDataId)/"))
            return epgData?.tvgId
        }
        print("[Dispatcharr] Resolved EPG sources for \(kind) in \(milliseconds(since: resolveStart))ms")

        return items.map { $0.toChannel() }
    }

    /// Lightweight fetch of just the catch-up capability per channel (#119),
    /// for enriching a channel list already loaded via
    /// `getChannelSummary(profileId:)` — confirmed against a live server
    /// that its `summary/` serializer omits `is_catchup`/`catchup_days`
    /// entirely (unlike the full `ChannelSerializer`). Skips the tvg_id/EPG
    /// resolution `getChannels()` does, since callers only need these two
    /// fields. Keyed by channel id.
    func getChannelCatchupInfo() async throws -> [Int: (isCatchup: Bool, catchupDays: Int)] {
        guard !config.isDemoMode, !useOutputEndpoints else { return [:] }
        let items: [DispatcharrChannel] = try await fetchAllPages(connection.url("/api/channels/channels/?page_size=10000"))
        return Dictionary(items.map { ($0.id, (isCatchup: $0.isCatchup, catchupDays: $0.catchupDays)) },
                          uniquingKeysWith: { _, latest in latest })
    }

    func getChannelProfiles() async throws -> [ChannelProfile] {
        guard !config.isDemoMode else { return DemoDataProvider.channelProfiles }
        if useOutputEndpoints { return [] }
        return try await fetchAllPages(connection.url("/api/channels/profiles/"))
    }

    func getChannelGroups() async throws -> [ChannelGroup] {
        guard !config.isDemoMode else { return DemoDataProvider.channelGroups }
        if useOutputEndpoints { return outputChannelGroups }
        return try await fetchAllPages(connection.url("/api/channels/groups/"))
    }

    func channelIconURL(channelId: Int) throws -> URL? {
        guard !config.isDemoMode else { return DemoDataProvider.channelIconURL(channelId: channelId) }
        if let urlString = channelLogoURLs[channelId], let url = URL(string: urlString) {
            return config.routedServerURL(url, activeBaseURL: baseURL)
        }
        guard let logoId = channelIndex.logoIds[channelId], let token = accessToken else { return nil }
        return connection.url("/api/channels/logos/\(logoId)/cache/?\(useApiKeyAuth ? "api_key" : "token")=\(token)")
    }

    // MARK: - Stream Switching

    /// Streams assigned to a channel, in the channel's configured order.
    func getChannelStreams(channelId: Int) async throws -> [ChannelStream] {
        guard !config.isDemoMode, !useOutputEndpoints else { return [] }
        return try await authenticatedRequest(connection.url("/api/channels/channels/\(channelId)/streams/"))
    }

    /// Resolves a proxy channel UUID (as reported by `/proxy/ts/status`) to its
    /// Dispatcharr channel id. Uses the map built while loading channels, falling
    /// back to the `by-uuids` endpoint when the channel list hasn't been loaded yet.
    func channelId(forUUID uuid: String) async -> Int? {
        if let cached = channelIndex.channelIdsByUUID[uuid] { return cached }
        guard !config.isDemoMode, !useOutputEndpoints,
              let body = try? JSONEncoder().encode(["uuids": [uuid]]),
              let channels: [DispatcharrChannel] = try? await authenticatedRequest(
                connection.url("/api/channels/channels/by-uuids/"), method: "POST", body: body
              ) else { return nil }
        for channel in channels {
            channelIndex.add(uuid: channel.uuid, for: channel.id)
        }
        return channelIndex.channelIdsByUUID[uuid]
    }

    /// Reverse of `channelId(forUUID:)` — resolves a numeric `Channel.id` (what
    /// the rest of the UI works with) to the Dispatcharr channel UUID the
    /// catch-up session API requires (#119). Populated by `getChannels()` /
    /// `getChannelSummary(profileId:)`, so callers should only rely on this
    /// after the channel list has loaded.
    func channelUUID(forChannelId id: Int) -> String? {
        channelIndex.uuids[id]
    }

    /// Switches the source an active channel is streaming from (admin only).
    func switchStream(channelUUID: String, streamId: Int) async throws {
        guard !config.isDemoMode else { return }
        guard !useOutputEndpoints else {
            throw PVRClientError.apiError("Stream switching requires API access")
        }
        let body = try JSONEncoder().encode(["stream_id": streamId])
        try await authenticatedRequestData(connection.url("/proxy/ts/change_stream/\(channelUUID)"), method: "POST", body: body)
    }
}
