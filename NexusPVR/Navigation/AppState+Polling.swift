//
//  AppState+Polling.swift
//  nextpvr-apple-client
//
//  What the sidebar badges and Settings keep up to date in the background
//

import Foundation

extension AppState {
    /// Runs `work` over and over, waiting the time it returns, or `interval`,
    /// between turns. Turns are skipped while the player is open, to reduce
    /// network and CPU use during playback.
    private func poll(
        every interval: Duration, _ work: @escaping @MainActor (AppState) async -> Duration?
    ) -> Task<Void, Never> {
        Task { [weak self] in
            while !Task.isCancelled {
                guard let isShowingPlayer = self?.isShowingPlayer else { return }
                var delay: Duration?
                if !isShowingPlayer, let state = self { delay = await work(state) }
                try? await Task.sleep(for: delay ?? interval)
            }
        }
    }

    // MARK: - Recordings in progress

    func startRecordingsActivityPolling(client: PVRClient) {
        recordingsActivityTask?.cancel()
        recordingsActivityTask = poll(every: .seconds(10)) { state in
            await state.refreshRecordingsActivity(client: client)
            return nil
        }
    }

    /// `clearing` also drops the badge, for a user without recordings.
    func stopRecordingsActivityPolling(clearing: Bool = false) {
        recordingsActivityTask?.cancel()
        recordingsActivityTask = nil
        if clearing { activeRecordingCount = 0 }
    }

    func refreshRecordingsActivity(client: PVRClient) async {
        guard client.isConfigured else {
            activeRecordingCount = 0
            return
        }
        // On a transient error, keep the last known badge state.
        if !client.isAuthenticated, (try? await client.authenticate()) == nil { return }
        guard let active = try? await client.getAllRecordings().recording else { return }
        set(\.activeRecordingCount, active.count)
    }

    #if DISPATCHERPVR
    // MARK: - Active streams and M3U accounts

    func startStreamCountPolling(client: DispatcherClient) {
        stopStreamCountPolling()
        // Streamer users (output-only) have no access to proxy/m3u APIs
        guard !client.useOutputEndpoints else { return }
        streamCountTask = poll(every: .seconds(10)) { state in
            // On an error the badge just isn't updated.
            if let status = try? await client.getProxyStatus() {
                state.set(\.activeStreamCount, status.activeCount)
            }
            if let accounts = try? await client.getM3UAccounts() {
                state.set(\.hasM3UErrors, accounts.contains { $0.isInUse && $0.hasFailed })
            }
            return nil
        }
    }

    func stopStreamCountPolling() {
        streamCountTask?.cancel()
        streamCountTask = nil
    }

    // MARK: - Server environment (#112)

    /// Whether the `EnvironmentSettings` endpoint is reachable for this
    /// client. Used by the Settings UI to decide between "loading…",
    /// "not available on this server version", and the populated IP/
    /// country panel. (#112)
    var environmentAvailable: Bool {
        guard let envClient = environmentClient else { return false }
        return !envClient.useOutputEndpoints
            && (!envClient.config.isDemoMode || envClient.config.isMockServer)
    }

    /// Polls quickly while the server looks its address up, then settles.
    func startEnvironmentSettingsRefresh(client: DispatcherClient) {
        stopEnvironmentSettingsRefresh()
        environmentClient = client
        guard environmentAvailable else {
            environmentSettings = nil
            return
        }
        var pendingDelays = EnvironmentSettings.pendingRetryDelays[...]
        environmentSettingsTask = poll(every: EnvironmentSettings.refreshInterval) { state in
            // On an error the UI keeps showing the last good value.
            guard let result = try? await client.getEnvironmentSettings() else { return nil }
            state.environmentSettings = result
            if result.isAwaitingLookup, let delay = pendingDelays.popFirst() { return delay }
            pendingDelays = EnvironmentSettings.pendingRetryDelays[...]
            return nil
        }
    }

    func stopEnvironmentSettingsRefresh() {
        environmentSettingsTask?.cancel()
        environmentSettingsTask = nil
    }
    #endif
}
