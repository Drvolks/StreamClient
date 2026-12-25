//
//  DispatcherClient+Listings.swift
//  DispatcherPVR
//
//  EPG listings
//

import Foundation

extension DispatcherClient {
    /// Listings for one channel, from the grid's default window (now-1h to
    /// now+24h) — callers only need what is on now and next.
    func getListings(channelId: Int) async throws -> [Program] {
        guard !config.isDemoMode else { return DemoDataProvider.listings(for: channelId) }
        let data = try await authenticatedRequestData(DispatcharrGridWindow.url(baseURL: baseURL, window: nil, profileId: nil))
        return try await mapGrid(data).listings[channelId] ?? []
    }

    /// Fast first-paint EPG fetch via /api/epg/grid/ — returns programs in the
    /// real Dispatcharr grid window (now-1h to now+24h). Falls back to the full
    /// listings on the XMLTV path since /output/epg has no time filter.
    func getFastListings(for channels: [Channel], profileId: Int? = nil) async throws -> [Int: [Program]] {
        guard !config.isDemoMode else { return DemoDataProvider.allListings(for: channels) }
        if useOutputEndpoints {
            return try await getAllListingsFromEPG(channels: channels)
        }
        if !isAuthenticated {
            try await authenticate()
        }
        let start = CFAbsoluteTimeGetCurrent()
        let data = try await fastGridData(profileId: profileId)
        let result = try await mapGrid(data).listings
        let count = result.values.reduce(0) { $0 + $1.count }
        print("[Dispatcharr] Grid: \(count) programs across \(result.count) channels in \(milliseconds(since: start))ms")
        return result
    }

    /// Listings overlapping `window`, from the windowed grid (#157). Unlike
    /// `/api/epg/programs/`, the grid includes the programmes Dispatcharr
    /// generates for channels without real EPG, honours EPG overrides and only
    /// covers channels this user can see.
    ///
    /// Returns nil when windows aren't available — the XMLTV fallback, demo
    /// mode, or a server that predates them — so the caller can fall back to
    /// `getAllListings`.
    func getListings(for channels: [Channel], in window: DateInterval, profileId: Int?) async throws -> [Int: [Program]]? {
        guard !config.isDemoMode, !useOutputEndpoints else { return nil }
        if !isAuthenticated {
            try await authenticate()
        }
        guard !useOutputEndpoints else { return nil }
        if gridWindowSupport == nil {
            _ = try await probeGridWindowSupport()
        }
        guard gridWindowSupport == true else { return nil }
        let url = DispatcharrGridWindow.url(baseURL: baseURL, window: window, profileId: profileId)

        // The grid is streamed, so a server-side failure mid-response arrives
        // as a truncated body under a 200. Ask once more before giving up on
        // this window; the caller keeps whatever it already has.
        for attempt in 1...2 {
            let data = try await authenticatedRequestData(url)
            do {
                let grid = try await mapGrid(data, checking: window)
                guard grid.respectsWindow else {
                    print("[Dispatcharr] Grid ignored the requested window, using full listings instead")
                    gridWindowSupport = false
                    return nil
                }
                return grid.listings
            } catch is DecodingError {
                print("[Dispatcharr] Grid response was truncated (attempt \(attempt)/2)")
            }
        }
        throw PVRClientError.invalidResponse
    }

    /// Full-EPG download from `/api/epg/programs/`. Legacy path, used only
    /// when `getListings(for:in:profileId:)` reports windows as unavailable.
    func getAllListings(for channels: [Channel]) async throws -> [Int: [Program]] {
        guard !config.isDemoMode else { return DemoDataProvider.allListings(for: channels) }
        if useOutputEndpoints {
            return try await getAllListingsFromEPG(channels: channels)
        }
        let programs: [DispatcharrProgram] = try await fetchAllPages(
            connection.url("/api/epg/programs/?page_size=50000"), maxPages: 50
        )
        let index = channelIndex
        return await Task.detached(priority: .userInitiated) {
            DispatcharrEPGProgramMapper.map(programs: programs, index: index, sortByStart: false)
        }.value
    }

    /// Body of the first-paint grid request. While window support is unknown
    /// this is also where it gets settled, at no cost to an older server: its
    /// answer to the probe is the default window, i.e. this very payload.
    private func fastGridData(profileId: Int?) async throws -> Data {
        if gridWindowSupport == nil, let defaultWindowBody = try await probeGridWindowSupport() {
            return defaultWindowBody
        }
        // `channel_profile_id` arrived with the windowed grid.
        let profile = gridWindowSupport == true ? profileId : nil
        return try await authenticatedRequestData(DispatcharrGridWindow.url(baseURL: baseURL, window: nil, profileId: profile))
    }

    /// Settles `gridWindowSupport` by asking for a window that ends before it
    /// starts. A server that understands `start`/`end` rejects it with a 400
    /// before touching the database; an older one ignores both and answers
    /// its default window, whose body is returned so it isn't wasted.
    /// Concurrent callers share one request.
    private func probeGridWindowSupport() async throws -> Data? {
        if let running = gridWindowProbe {
            return try await running.value
        }
        let task = Task { () -> Data? in
            let (data, response) = try await self.authenticatedResponse(
                DispatcharrGridWindow.probeURL(baseURL: self.baseURL),
                expectedStatusCodes: [DispatcharrGridWindow.rejectedWindowStatus]
            )
            guard let supported = DispatcharrGridWindow.supportsWindows(probeStatus: response.statusCode) else {
                throw PVRClientError.apiError("HTTP \(response.statusCode): EPG grid unavailable")
            }
            try Task.checkCancellation()
            self.gridWindowSupport = supported
            print("[Dispatcharr] Windowed EPG grid \(supported ? "supported" : "not supported, using /api/epg/programs/")")
            return supported ? nil : data
        }
        gridWindowProbe = task
        defer {
            if gridWindowProbe == task { gridWindowProbe = nil }
        }
        return try await task.value
    }

    /// Decodes a grid body and maps it onto channels, off the main actor.
    /// With `window`, also reports whether the server kept to it.
    private func mapGrid(
        _ data: Data,
        checking window: DateInterval? = nil
    ) async throws -> (listings: [Int: [Program]], respectsWindow: Bool) {
        let index = channelIndex
        return try await Task.detached(priority: .userInitiated) {
            let programs = try JSONDecoder().decode(DispatcharrEPGGridResponse.self, from: data).data
            if let window, !DispatcharrGridWindow.respectsWindow(programs, window: window) {
                return ([:], false)
            }
            return (DispatcharrEPGProgramMapper.map(programs: programs, index: index, sortByStart: true), true)
        }.value
    }
}
