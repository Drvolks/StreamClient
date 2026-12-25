//
//  ChannelCatchupView.swift
//  NexusPVR
//
//  Archived programs available for one Dispatcharr catch-up channel.
//

import SwiftUI

#if DISPATCHERPVR
struct ChannelCatchupView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache

    let channel: Channel

    @State private var programs: [Program] = []
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                PageMessage.loading("Loading catch-up programs...", tint: Theme.catchup)
            } else if programs.isEmpty {
                PageMessage(
                    systemImage: "clock.arrow.circlepath",
                    tint: Theme.catchup,
                    title: "No Catch-up Programs",
                    detail: "No archived programs are currently available for \(channel.name)."
                )
                .tvOSFocusableEmptyState()
            } else {
                ProgramResultsList(
                    results: programs.map { MatchingProgram(program: $0, channel: channel) },
                    identifier: "channel-catchup-results"
                )
            }
        }
        .navigationTitle("\(channel.name) Catch-up")
        .accessibilityIdentifier("channel-catchup-view")
        .background(Theme.background)
        .task {
            await loadPrograms()
        }
        #if os(tvOS)
        .onExitCommand {
            appState.selectedCatchupChannel = nil
        }
        #endif
    }

    private func loadPrograms() async {
        isLoading = true

        let now = Date()
        if let oldestArchiveDate = Calendar.current.date(
            byAdding: .day,
            value: -channel.catchupDays,
            to: now
        ) {
            await epgCache.ensureDays(from: oldestArchiveDate, through: now, using: client)
        }

        guard !Task.isCancelled else { return }
        programs = CatchupAvailability.availablePrograms(
            from: epgCache.epg[channel.id, default: []],
            channelIsCatchup: channel.isCatchup,
            catchupDays: channel.catchupDays,
            now: now
        )
        isLoading = false
    }
}
#endif
