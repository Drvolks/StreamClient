//
//  NextPVRClient+Channels.swift
//  nextpvr-apple-client
//
//  Channels, channel groups and listings
//

import Foundation

extension NextPVRClient {
    func getChannels() async throws -> [Channel] {
        guard !config.isDemoMode else { return DemoDataProvider.channels }
        return try await channels()
    }

    /// `channel.list`, narrowed to one group when given. The group name is the
    /// id NextPVR expects.
    private func channels(inGroupNamed name: String? = nil) async throws -> [Channel] {
        let response: ChannelListResponse = try await request("channel.list", params: name.map { ["group_id": $0] } ?? [:])
        return response.channels ?? []
    }

    /// The server's custom channel groups and the channels in each (#158).
    ///
    /// NextPVR keys groups by name: `channel.groups` lists them and
    /// `channel.list&group_id=<name>` returns only that group's channels, so
    /// membership costs one request per group. Those run concurrently, and a
    /// group whose request fails is reported as empty rather than failing the
    /// whole catalogue.
    ///
    /// Never throws for an unsupported or group-less server — it returns
    /// `ChannelGroupCatalog.empty`, so the plain `channel.list` catalogue keeps
    /// working as the complete channel list.
    func getChannelGroupCatalog() async throws -> ChannelGroupCatalog {
        guard !config.isDemoMode else { return DemoDataProvider.channelGroupCatalog }

        let names: [String]
        do {
            let response: ChannelGroupListResponse = try await request("channel.groups")
            names = response.groupNames
        } catch {
            // Older builds — and servers with the method disabled — answer with
            // an error or an unparseable body. Groups are optional, so degrade
            // to "no groups" instead of breaking the channel load.
            print("[NextPVR] channel.groups unavailable: \(error.localizedDescription)")
            return .empty
        }

        let groups = names.map { ChannelGroup(name: $0) }
        guard !groups.isEmpty else { return .empty }
        let start = CFAbsoluteTimeGetCurrent()
        // The EPG fetch caps its requests in flight the same way.
        let members = await groups.concurrentMap(limit: 5) { [self] group in
            (group.id, ((try? await channels(inGroupNamed: group.name)) ?? []).map(\.id))
        }
        print("[NextPVR] Channel groups: \(groups.count) in \(milliseconds(since: start))ms")
        return ChannelGroupCatalog(groups: groups, channelIdsByGroupId: Dictionary(uniqueKeysWithValues: members))
    }

    func channelIconURL(channelId: Int) throws -> URL? {
        guard !config.isDemoMode else { return DemoDataProvider.channelIconURL(channelId: channelId) }
        guard let sid else { throw PVRClientError.sessionExpired }
        return connection.url("/service?method=channel.icon&channel_id=\(channelId)&sid=\(sid)")
    }

    // MARK: - EPG / Listings

    func getListings(channelId: Int) async throws -> [Program] {
        try await getListings(channelId: channelId, window: nil)
    }

    /// Listings of one channel, limited to `window` (unix seconds) when given.
    private func getListings(channelId: Int, window: (start: Int, end: Int)?) async throws -> [Program] {
        guard !config.isDemoMode else { return DemoDataProvider.listings(for: channelId) }
        var params = ["channel_id": String(channelId)]
        if let window {
            params["start"] = String(window.start)
            params["end"] = String(window.end)
        }
        let response: ProgramListingsResponse = try await request("channel.listings", params: params)
        return response.listings ?? []
    }

    func getAllListings(for channels: [Channel]) async throws -> [Int: [Program]] {
        try await fetchListingsConcurrently(for: channels, window: nil)
    }

    /// Fast first-paint: today + tomorrow only, fetched concurrently.
    func getFastListings(for channels: [Channel], profileId: Int? = nil) async throws -> [Int: [Program]] {
        // Cover roughly the visible guide window: 1h ago → 48h ahead.
        let now = Int(Date().timeIntervalSince1970)
        return try await fetchListingsConcurrently(for: channels, window: (now - 3600, now + 48 * 3600))
    }

    private func fetchListingsConcurrently(for channels: [Channel], window: (start: Int, end: Int)?) async throws -> [Int: [Program]] {
        guard !config.isDemoMode else { return DemoDataProvider.allListings(for: channels) }

        // Ensure we're authenticated once before kicking off concurrent requests.
        // After the SID is established, NextPVR safely handles concurrent calls on the same session.
        if !isAuthenticated {
            try await authenticate()
        }
        let listings = await channels.map(\.id).concurrentMap(limit: 10) { [self] channelId in
            (channelId, (try? await getListings(channelId: channelId, window: window)) ?? [])
        }
        return Dictionary(listings, uniquingKeysWith: { _, latest in latest })
    }
}
