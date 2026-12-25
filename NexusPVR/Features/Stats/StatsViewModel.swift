//
//  StatsViewModel.swift
//  PVR Client
//
//  State of the Status page, refreshed every five seconds
//

import Combine
import Foundation

@MainActor
final class StatsViewModel: ObservableObject {
    @Published private(set) var channels: [ProxyChannelStatus] = []
    @Published private(set) var accounts: [M3UAccount] = []
    @Published private(set) var activeCount = 0
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?
    @Published private(set) var switchError: String?
    /// Keyed by the proxy channel UUID.
    @Published private var sources: [String: ChannelSources] = [:]

    func keepRefreshing(client: any StreamStatusProviding, appState: AppState) async {
        while !Task.isCancelled {
            await refresh(client: client, appState: appState)
            try? await Task.sleep(for: .seconds(5))
        }
    }

    func refresh(client: any StreamStatusProviding, appState: AppState) async {
        isLoading = channels.isEmpty && accounts.isEmpty
        error = nil
        do {
            let status = try await client.getProxyStatus()
            channels = status.channels ?? []
            activeCount = status.activeCount
            appState.activeStreamCount = activeCount
            settleSources()
        } catch {
            self.error = error.localizedDescription
        }
        // The accounts are only informational: keep the last ones on an error.
        if let all = try? await client.getM3UAccounts() {
            accounts = all.filter(\.isInUse)
            appState.hasM3UErrors = accounts.contains(where: \.hasFailed)
        }
        isLoading = false
    }

    func profileName(forId id: Int) -> String? {
        accounts.lazy.flatMap(\.profiles).first { $0.id == id }?.name
    }

    func accountName(forId id: Int) -> String? {
        accounts.first { $0.id == id }?.name
    }

    // MARK: - Stream Switching (#116)

    func sources(of channel: ProxyChannelStatus) -> ChannelSources {
        channel.channelId.flatMap { sources[$0] } ?? ChannelSources()
    }

    func activeStreamId(of channel: ProxyChannelStatus) -> Int? {
        sources(of: channel).pick?.streamId ?? channel.streamId
    }

    /// Loads the streams assigned to a channel once per active channel.
    func loadStreams(for channel: ProxyChannelStatus, client: any StreamStatusProviding) async {
        guard let uuid = channel.channelId?.nonEmpty, sources[uuid]?.streams == nil else { return }
        sources[uuid, default: ChannelSources()].streams = []
        if let id = await client.channelId(forUUID: uuid), let streams = try? await client.getChannelStreams(channelId: id) {
            sources[uuid]?.streams = streams
        } else {
            // E.g. a channel removed on the server: allow a retry later.
            sources[uuid]?.streams = nil
        }
    }

    func switchStream(
        channel: ProxyChannelStatus, to stream: ChannelStream, client: any StreamStatusProviding, appState: AppState
    ) async {
        guard let uuid = channel.channelId?.nonEmpty, !sources(of: channel).isSwitching else { return }
        switchError = nil
        sources[uuid, default: ChannelSources()].isSwitching = true
        defer { sources[uuid]?.isSwitching = false }
        do {
            try await client.switchStream(channelUUID: uuid, streamId: stream.id)
            sources[uuid]?.pick(stream.id)
            await refresh(client: client, appState: appState)
        } catch {
            switchError = "Could not switch to \(stream.displayName): \(error.localizedDescription)"
        }
    }

    /// Forgets the channels that stopped streaming. One being switched briefly
    /// drops out of the status while its source restarts, so it is kept.
    private func settleSources() {
        let active = Dictionary(channels.compactMap { channel in channel.channelId.map { ($0, channel) } }, uniquingKeysWith: { $1 })
        sources = sources.filter { active[$0.key] != nil || $0.value.isSwitching }
        for (uuid, channel) in active { sources[uuid]?.settle(serverStreamId: channel.streamId) }
    }
}
