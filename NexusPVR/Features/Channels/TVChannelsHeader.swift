//
//  TVChannelsHeader.swift
//  PVR Client
//
//  Header of the Channels page: search, filters with their drawer, and refresh
//

import SwiftUI

#if os(tvOS)
struct TVChannelsHeader: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    let title: String
    let count: Int
    @Binding var openFilter: ChannelFilterKind?
    let onRefresh: () -> Void

    @FocusState private var focusedOption: String?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(
                kicker: "Channels", title: title, readout: count.counted("channel"), spacing: Theme.spacingMD
            ) {
                TVSearchButton(
                    prompt: "Search channels...", text: $appState.guideChannelFilter,
                    width: 356, identifier: "channels-view-field"
                )
                ForEach(epgCache.filterKinds, id: \.self) { kind in
                    Button {
                        toggle(kind)
                    } label: {
                        TVFilterPill(kind: kind, value: appState.channelFilter(kind))
                    }
                    .accessibilityLabel("Show \(kind.title.lowercased()) filters")
                }
                // tvOS has no pull gesture (#118).
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise").tvPill()
                }
                .disabled(epgCache.isRefreshing)
                .accessibilityLabel("Refresh channels")
                .accessibilityIdentifier("channels-refresh-button")
            }
            if let openFilter {
                TVFilterDrawer(kind: openFilter) {
                    ForEach(epgCache.filterOptions(openFilter)) { option in
                        Button {
                            appState.selectChannelFilter(openFilter, option.value)
                            toggle(openFilter)
                        } label: {
                            TVFilterDrawerRow(title: option.name)
                        }
                        .focused($focusedOption, equals: option.id)
                    }
                }
                .frame(maxHeight: 420)
                .focusSection()
            }
        }
        .buttonStyle(TVMidnightButtonStyle(focusScale: 1))
        .focusSection()
    }

    private func toggle(_ kind: ChannelFilterKind) {
        let isOpening = openFilter != kind
        withAnimation(.easeInOut(duration: Theme.animationDuration)) {
            openFilter = isOpening ? kind : nil
        }
        guard isOpening else { return }
        // Once the drawer is on screen: focus the current option.
        let current = ChannelFilterOption(name: "", value: appState.channelFilter(kind))
        DispatchQueue.main.async { focusedOption = current.id }
    }
}
#endif
