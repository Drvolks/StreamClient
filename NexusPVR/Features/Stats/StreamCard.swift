//
//  StreamCard.swift
//  PVR Client
//
//  A channel being streamed: its figures, source and viewers
//

import SwiftUI

#if DISPATCHERPVR && !os(tvOS)
struct StreamCard: View {
    let channel: ProxyChannelStatus
    let profileName: String?
    /// No streams hides the source switcher (#116).
    let sources: ChannelSources
    let activeStreamId: Int?
    let accountName: (Int) -> String?
    let onSelect: (ChannelStream) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(channel.displayName)
                    .font(.archivo(17, .extraBold))
                    .textCase(.uppercase)
                    .foregroundStyle(MidnightPalette.ink)
                    .lineLimit(1)
                if let profileName {
                    StatusBadge(label: profileName, ink: MidnightPalette.accentSoft, fill: MidnightPalette.barSoft)
                }
                Spacer()
                StateChip(state: channel.state)
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .topLeading)],
                alignment: .leading, spacing: 12
            ) {
                ForEach(channel.figures, id: \.label) { figure in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(figure.label)
                            .midnightKicker(9)
                            .foregroundStyle(MidnightPalette.inkFaint)
                        Text(figure.value)
                            .midnightMeta(13.5, weight: .semibold)
                            .foregroundStyle(MidnightPalette.ink)
                            .lineLimit(1)
                    }
                }
            }
            if let streams = sources.streams, !streams.isEmpty { streamPicker(streams) }
            if let viewers = channel.clients, !viewers.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Connected clients · \(channel.clientCount ?? viewers.count)")
                        .midnightKicker(9.5)
                        .foregroundStyle(MidnightPalette.inkSoft)
                        .padding(.bottom, 6)
                    ForEach(viewers, content: viewerRow)
                }
            }
        }
        .padding(16)
        .background(MidnightPalette.cellRest)
        .midnightOutline(Rectangle(), MidnightPalette.lineSoft)
    }

    /// A Settings-style row: label on the left, menu picker on the right.
    private func streamPicker(_ streams: [ChannelStream]) -> some View {
        HStack(spacing: 10) {
            Text("Active stream")
                .font(.archivo(15, .extraBold))
                .foregroundStyle(MidnightPalette.ink)
            Spacer(minLength: Theme.spacingMD)
            if sources.isSwitching {
                ProgressView().controlSize(.small)
            }
            MidnightPicker(
                title: "Active stream",
                selection: Binding(get: { activeStreamId ?? -1 }, set: { id in
                    guard id != activeStreamId, let stream = streams.first(where: { $0.id == id }) else { return }
                    onSelect(stream)
                }),
                options: streams.map { ($0.label(accountNameLookup: accountName), $0.id) }
            )
            .disabled(sources.isSwitching)
            .accessibilityIdentifier("stats-stream-picker")
        }
        .padding(.vertical, 6)
        .midnightRule()
    }

    private func viewerRow(_ viewer: ProxyClientInfo) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(viewer.ipAddress)
                .midnightMeta(12, weight: .semibold)
                .foregroundStyle(MidnightPalette.ink)
            Text(viewer.userAgent)
                .font(.archivo(11.5))
                .foregroundStyle(MidnightPalette.inkFaint)
                .lineLimit(1)
            Spacer()
            if let since = viewer.connectedTime {
                Text(ProxyChannelStatus.durationText(since))
                    .midnightMeta(12, weight: .semibold)
                    .foregroundStyle(MidnightPalette.accentSoft)
            }
        }
        .padding(.vertical, 7)
        .midnightRule(edge: .top)
    }
}
#endif
