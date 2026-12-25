//
//  StatsView.swift
//  PVR Client
//
//  Active streams and M3U accounts on the server (Dispatcharr)
//

import SwiftUI

#if DISPATCHERPVR && !os(tvOS)
struct StatsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var client: PVRClient
    @StateObject private var model = StatsViewModel()
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            PageHeader(
                kicker: "Server",
                title: "Status",
                readout: [
                    model.activeCount.counted("active channel"),
                    model.accounts.isEmpty ? nil : model.accounts.count.counted("M3U account")
                ].dotted
            )
            #endif
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let message = model.switchError {
                        SettingsHint(text: message)
                            .padding(.top, 14)
                    }
                    MidnightSectionHeader(title: "Active streams", meta: model.activeCount.counted("channel"))
                    streams
                        .padding(.top, 12)
                    if !model.accounts.isEmpty {
                        MidnightSectionHeader(title: "M3U accounts", meta: model.accounts.count.counted("account"))
                            .padding(.top, 10)
                        ForEach(model.accounts, content: M3UAccountRow.init)
                    }
                }
                #if os(macOS)
                .padding(.horizontal, 20)
                .padding(.bottom, Theme.spacingLG)
                #else
                .padding(.horizontal, 16)
                .padding(.bottom, 120)
                #endif
            }
        }
        .background(MidnightGradients.ground(colorScheme))
        .task { await model.keepRefreshing(client: client, appState: appState) }
        #if os(iOS)
        .midnightNavigationTitle(
            "Status", kicker: "\(model.activeCount) active · \(model.accounts.count.counted("account"))"
        )
        #endif
    }

    @ViewBuilder
    private var streams: some View {
        if !model.channels.isEmpty {
            VStack(spacing: 12) {
                ForEach(model.channels, content: card)
            }
        } else if model.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            Text(model.error ?? "Channels appear here while they are being streamed.")
                .font(.archivo(12.5))
                .foregroundStyle(model.error == nil ? MidnightPalette.inkSoft : MidnightPalette.danger)
                .padding(.vertical, 8)
        }
    }

    private func card(_ channel: ProxyChannelStatus) -> some View {
        let canSwitch = client.canSwitchStreams(userLevel: appState.userLevel)
        return StreamCard(
            channel: channel,
            profileName: channel.profileLabel(nameLookup: model.profileName),
            sources: canSwitch ? model.sources(of: channel) : ChannelSources(),
            activeStreamId: model.activeStreamId(of: channel),
            accountName: model.accountName
        ) { stream in
            Task { await model.switchStream(channel: channel, to: stream, client: client, appState: appState) }
        }
        .task(id: channel.id) {
            if canSwitch { await model.loadStreams(for: channel, client: client) }
        }
    }
}
#endif
