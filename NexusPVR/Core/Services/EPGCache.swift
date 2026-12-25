//
//  EPGCache.swift
//  PVR Client
//
//  Central cache of the channels and the guide.
//  Loads everything upfront, so that the guide, search and topics need no
//  further requests.
//

import SwiftUI
import Combine

@MainActor
final class EPGCache: ObservableObject {
    /// The loaded channels, by number. Dispatcharr narrows them to the profile
    /// they were loaded for.
    @Published var channels: [Channel] = [] {
        didSet { channelMap = Dictionary(channels.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }
    }
    /// Every channel, whatever the profile, so that a profile can't make the
    /// other groups and profiles disappear from the filters.
    @Published var guideSidebarChannels: [Channel] = []
    @Published var channelProfiles: [ChannelProfile] = []
    @Published var channelGroups: [ChannelGroup] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasLoaded = false
    @Published private(set) var isFullyLoaded = false
    /// True while a refresh is in flight. Unlike with `isLoading`, the
    /// existing data stays on screen.
    @Published private(set) var isRefreshing = false
    /// When the channels were last fetched, by a load or a refresh (see
    /// `EPGActivationRefreshPolicy`).
    private(set) var lastRefreshDate: Date?
    @Published private(set) var error: String?
    /// Start of the oldest program in the cache: the guide goes no further back.
    @Published private(set) var earliestEPGDate: Date?

    private(set) var channelMap: [Int: Channel] = [:]
    private(set) var epg: ProgramListings = [:] {
        didSet { epgGeneration &+= 1 }
    }
    /// Bumped whenever `epg` changes, for the views that keep a slice of it
    /// (see `GuideViewModel.visiblePrograms(for:)`, #141).
    private(set) var epgGeneration = 0
    /// Bumped whenever `epg` is replaced rather than merged into. A request
    /// captures it and drops its listings once it no longer matches, so they
    /// can't land in a cache loaded for another profile or server.
    private(set) var epgEpoch = 0
    /// The start of each day whose listings are completely in the cache.
    var loadedDays: Set<Date> = []
    /// Set once every day the server has is in the cache, for the servers that
    /// can't send a single one.
    var hasCompleteEPG = false
    /// Requests in flight, by day, so that date navigation joins the
    /// background preload's request instead of repeating it.
    var dayLoads: [Date: Task<EPGDayLoadOutcome, Never>] = [:]
    /// The profile the channels were loaded for. Day requests pass it, so the
    /// server only sends that profile's programs.
    private(set) var loadedProfileId: Int?
    private(set) var backgroundLoadTask: Task<Void, Never>?
    private var isLoadInProgress = false
    /// Bumped by `invalidate()` and by every `loadData`. A load captures it
    /// and drops its results once it no longer matches: an invalidated load
    /// that kept going would make the replacement `loadData` return early, so
    /// the pages waited on `hasLoaded` forever (#179).
    private var loadGeneration = 0

    // MARK: - Loading

    func loadData(using client: PVRClient, profileId: Int? = nil) async {
        guard !isLoadInProgress, isConfigured(client) else { return }
        cancelBackgroundLoad()
        loadGeneration &+= 1
        isLoadInProgress = true
        isLoading = true
        hasLoaded = false
        isFullyLoaded = false
        error = nil
        replaceEPG(with: [:])
        loadedProfileId = profileId
        await load(using: client, profileId: profileId, keepsContent: false)
    }

    /// Fetches everything again, for what changed on the server. Unlike with
    /// `reloadData`, the cached data stays on screen until the new data has
    /// arrived.
    func refresh(using client: PVRClient, profileId: Int? = nil) async {
        guard !isRefreshing, isConfigured(client) else { return }
        // It would merge stale listings on top of the ones about to arrive.
        cancelBackgroundLoad()
        isRefreshing = true
        defer { isRefreshing = false }
        await load(using: client, profileId: profileId, keepsContent: true)
    }

    func reloadData(using client: PVRClient, profileId: Int? = nil) async {
        let sidebarChannels = guideSidebarChannels
        invalidate()
        if profileId != nil {
            guideSidebarChannels = sidebarChannels
        }
        await loadData(using: client, profileId: profileId)
    }

    func invalidate() {
        loadGeneration &+= 1
        cancelBackgroundLoad()
        channels = []
        guideSidebarChannels = []
        channelProfiles = []
        channelGroups = []
        replaceEPG(with: [:])
        loadedProfileId = nil
        isLoading = false
        hasLoaded = false
        isFullyLoaded = false
        error = nil
        lastRefreshDate = nil
    }

    /// Whether returning to the foreground should call `refresh` — the one
    /// check the Guide and Channels pages share (#166).
    func shouldRefreshOnActivation(using client: PVRClient, now: Date = Date()) -> Bool {
        EPGActivationRefreshPolicy.shouldRefresh(
            isConfigured: client.isConfigured,
            hasLoaded: hasLoaded,
            isLoading: isLoading,
            isRefreshing: isRefreshing,
            hasActiveLiveStream: client.hasActiveLiveStream,
            lastRefreshDate: lastRefreshDate,
            now: now
        )
    }

    private func isConfigured(_ client: PVRClient) -> Bool {
        if !client.isConfigured { error = "Server not configured" }
        return client.isConfigured
    }

    private func cancelBackgroundLoad() {
        backgroundLoadTask?.cancel()
        backgroundLoadTask = nil
        isLoadInProgress = false
    }

    /// Fetches the channels, then the few hours of guide the server sends the
    /// fastest, then the days around in the background.
    ///
    /// With `keepsContent`, the channels only show along with their programs.
    private func load(using client: PVRClient, profileId: Int?, keepsContent: Bool) async {
        let generation = loadGeneration
        let start = CFAbsoluteTimeGetCurrent()
        do {
            let catalog = try await fetchCatalog(using: client, profileId: profileId)
            guard generation == loadGeneration else { return }
            if !keepsContent { show(catalog, profileId: profileId, using: client) }

            let listings = try? await client.getFastListings(for: catalog.channels, profileId: profileId)
            guard generation == loadGeneration else { return }
            if keepsContent {
                show(catalog, profileId: profileId, using: client)
                // Not merged: the programs removed on the server must go. Every
                // day is due a new request, even when these didn't arrive.
                replaceEPG(with: listings ?? epg)
            } else if let listings {
                // The cache was emptied above, and the days requested since
                // (the catch-up history) must stay.
                merge(listings)
            }
            print("[EPGCache] \(channels.count) channels, \(listings?.programCount ?? 0) programs: \(milliseconds(since: start))ms")
            loadRemainingDays(using: client)
        } catch {
            guard generation == loadGeneration else { return }
            self.error = error.localizedDescription
            isLoading = false
            isLoadInProgress = false
            hasLoaded = true
            print("[EPGCache] Load failed after \(milliseconds(since: start))ms: \(error.localizedDescription)")
        }
    }

    private func fetchCatalog(using client: PVRClient, profileId: Int?) async throws -> ChannelCatalog {
        if !client.isAuthenticated {
            try await client.authenticate()
        }
        #if DISPATCHERPVR
        return ChannelCatalog(
            channels: try await client.getChannelSummary(profileId: profileId).sorted { $0.number < $1.number },
            profiles: try? await client.getChannelProfiles(),
            groups: try? await client.getChannelGroups()
        )
        #else
        return ChannelCatalog(channels: try await client.getChannels().sorted { $0.number < $1.number })
        #endif
    }

    private func show(_ catalog: ChannelCatalog, profileId: Int?, using client: PVRClient) {
        channels = catalog.channels
        if profileId == nil || guideSidebarChannels.isEmpty {
            guideSidebarChannels = channels
        }
        channelProfiles = catalog.profiles ?? channelProfiles
        channelGroups = catalog.groups ?? channelGroups
        loadedProfileId = profileId
        error = nil
        hasLoaded = true
        isLoading = false
        lastRefreshDate = Date()
        completeChannels(using: client)
    }

    private func loadRemainingDays(using client: PVRClient) {
        isLoadInProgress = true
        backgroundLoadTask = Task { [weak self] in
            guard let self else { return }
            let start = CFAbsoluteTimeGetCurrent()
            do {
                if await !preloadDays(using: client) {
                    try await loadFullEPG(using: client)
                }
                guard !Task.isCancelled else { return }
                isFullyLoaded = true
                print("[EPGCache] Full EPG: \(epg.programCount) programs in \(milliseconds(since: start))ms")
            } catch {
                guard !Task.isCancelled else { return }
                print("[EPGCache] EPG load failed: \(error.localizedDescription)")
            }
            isLoadInProgress = false
        }
    }

    // MARK: - Channel details

    /// Adds what the channel list leaves out. Runs in the background, so that
    /// it never delays the guide.
    private func completeChannels(using client: PVRClient) {
        Task { [weak self] in
            #if DISPATCHERPVR
            // `summary/` has no catch-up fields; the full channel list does (#119).
            guard let info = try? await client.getChannelCatchupInfo(), !info.isEmpty else { return }
            self?.updateChannels { channel in
                info[channel.id].map { channel.withCatchup(isCatchup: $0.isCatchup, catchupDays: $0.catchupDays) } ?? channel
            }
            await self?.loadCatchupHistory(using: client)
            #else
            // One request for the list of groups, and one per group (#158).
            self?.applyChannelGroups((try? await client.getChannelGroupCatalog()) ?? .empty)
            #endif
        }
    }

    private func updateChannels(_ change: (Channel) -> Channel) {
        channels = channels.map(change)
        guideSidebarChannels = guideSidebarChannels.map(change)
    }

    #if !DISPATCHERPVR
    /// Replaces the groups and each channel's membership. An empty catalogue
    /// clears them, for a server without groups (any more).
    func applyChannelGroups(_ catalog: ChannelGroupCatalog) {
        channelGroups = catalog.groups
        updateChannels { $0.withGroupIds(catalog.membership[$0.id] ?? []) }
    }
    #endif

    // MARK: - Listings

    func merge(_ listings: ProgramListings) {
        epg = epg.adding(listings)
        earliestEPGDate = [earliestEPGDate, listings.earliestStart].compactMap(\.self).min()
    }

    /// Swaps the whole EPG for `listings`, forgetting which days were loaded
    /// and disowning any day request still in flight.
    private func replaceEPG(with listings: ProgramListings) {
        epgEpoch &+= 1
        for task in dayLoads.values { task.cancel() }
        dayLoads = [:]
        epg = listings
        earliestEPGDate = listings.earliestStart
        loadedDays = []
        hasCompleteEPG = false
    }
}
