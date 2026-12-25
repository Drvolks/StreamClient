//
//  EPGCache+Days.swift
//  PVR Client
//
//  Loading the guide day by day
//

import Foundation

extension EPGCache {
    /// How far the background preload reaches around today. The other days load
    /// on demand (`ensureDay`), so this only bounds what search and topics see
    /// without going there first.
    nonisolated static let preloadDaysBack = 1
    nonisolated static let preloadDaysForward = 14
    nonisolated private static let preloadConcurrency = 4
    /// Dispatcharr's own cap on how far back the grid looks.
    nonisolated private static let maximumHistoryDays = 30

    // MARK: - On demand

    /// Loads the day of `date` unless it is there already. Returns false when
    /// it can't be fetched; whatever was cached stays as it was.
    @discardableResult
    func ensureDay(_ date: Date, using client: PVRClient) async -> Bool {
        if hasCompleteEPG { return true }
        switch await loadDay(EPGDayWindows.day(containing: date), using: client) {
        case .loaded: return true
        case .failed: return false
        case .unsupported:
            // The background load downloads the full EPG, unless it failed or
            // was cancelled.
            await backgroundLoadTask?.value
            if !hasCompleteEPG { try? await loadFullEPG(using: client) }
            return hasCompleteEPG
        }
    }

    /// Loads every day from `start` through `end`, most recent first. Stops at
    /// the first one that can't be fetched rather than failing the same way for
    /// each.
    func ensureDays(from start: Date, through end: Date, using client: PVRClient) async {
        for day in EPGDayWindows.days(from: start, through: end).reversed() {
            guard !Task.isCancelled, await ensureDay(day.start, using: client) else { return }
        }
    }

    func prefetchAdjacentDays(around date: Date, using client: PVRClient) async {
        let day = EPGDayWindows.day(containing: date)
        async let _ = ensureDay(day.start.addingTimeInterval(-1), using: client)
        async let _ = ensureDay(day.end, using: client)
    }

    /// Loads the past days catch-up can still play, which the preload doesn't
    /// reach: how far back the archive goes isn't known until the catch-up
    /// info arrives.
    func loadCatchupHistory(using client: PVRClient) async {
        let daysBack = min(archiveDays, Self.maximumHistoryDays)
        let now = Date()
        guard daysBack > Self.preloadDaysBack,
              let oldest = Calendar.current.date(byAdding: .day, value: -daysBack, to: now) else { return }
        await ensureDays(from: oldest, through: now, using: client)
    }

    // MARK: - In the background

    /// Loads the days around today, nearest first. A day that fails is left
    /// out, to be requested again when the user goes there.
    ///
    /// Returns false, having loaded nothing, when the server can't send a
    /// single day.
    func preloadDays(using client: PVRClient) async -> Bool {
        let days = EPGDayWindows.preloadOrder(
            now: Date(), daysBack: Self.preloadDaysBack, daysForward: Self.preloadDaysForward
        )
        // Today goes first on its own, to settle whether the server can.
        guard let today = days.first else { return true }
        if await loadDay(today, using: client) == .unsupported { return false }
        let outcomes = await days.dropFirst().concurrentMap(limit: Self.preloadConcurrency) { day in
            Task.isCancelled ? .failed : await self.loadDay(day, using: client)
        }
        return !outcomes.contains(.unsupported)
    }

    /// For the servers that can't send a single day.
    func loadFullEPG(using client: PVRClient) async throws {
        let epoch = epgEpoch
        let listings = try await client.getAllListings(for: channels)
        guard epoch == epgEpoch else { return }
        merge(listings)
        hasCompleteEPG = true
    }

    /// Fetches a day, joining a request already in flight for it.
    private func loadDay(_ day: DateInterval, using client: PVRClient) async -> EPGDayLoadOutcome {
        if loadedDays.contains(day.start) { return .loaded }
        if let running = dayLoads[day.start] { return await running.value }

        let epoch = epgEpoch
        let task = Task { [weak self, channels, loadedProfileId] () -> EPGDayLoadOutcome in
            do {
                guard let listings = try await client.getListings(for: channels, in: day, profileId: loadedProfileId) else {
                    return .unsupported
                }
                guard let self, epoch == epgEpoch else { return .failed }
                merge(listings)
                loadedDays.insert(day.start)
                return .loaded
            } catch {
                print("[EPGCache] Day \(day.start) failed: \(error.localizedDescription)")
                return .failed
            }
        }
        dayLoads[day.start] = task
        let outcome = await task.value
        if dayLoads[day.start] == task {
            dayLoads[day.start] = nil
        }
        return outcome
    }
}
