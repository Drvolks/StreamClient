//
//  TVGuideHeader.swift
//  PVR Client
//
//  Header of the tvOS guide: its day, search, filters and refresh
//

import SwiftUI

#if os(tvOS)
struct TVGuideHeader: View {
    static let height: CGFloat = 78

    @EnvironmentObject private var epgCache: EPGCache
    @ObservedObject var viewModel: GuideViewModel
    /// Nil while the focus is in the grid.
    let focusedItem: GuideHeaderItem?
    let isSearching: Bool
    @Binding var requestsKeyboard: Bool
    let onEditing: (Bool) -> Void

    var body: some View {
        PageHeader(
            kicker: "Guide",
            title: epgCache.channelsTitle(group: viewModel.selectedGroupId, profile: viewModel.selectedProfileId),
            spacing: Theme.spacingMD
        ) {
            icon("chevron.left", .previousDay, isEnabled: viewModel.canGoToPreviousDay)
            Text(viewModel.selectedDate, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                .font(.archivo(Theme.scaledFont(19), .extraBold))
                .textCase(.uppercase)
                .foregroundStyle(MidnightPalette.ink)
            icon("chevron.right", .nextDay)

            Rectangle().fill(MidnightPalette.line).frame(width: 1, height: 30)

            TVSearchPill(
                prompt: "Search channels...", text: viewModel.channelSearchText, maxWidth: .infinity,
                isFocused: focusedItem == .search || isSearching
            )
            .tvKeyboard(
                "Search channels...", text: $viewModel.channelSearchText,
                isRequested: $requestsKeyboard, onEditing: onEditing
            )
            ForEach(epgCache.filterKinds, id: \.self) { kind in
                TVFilterPill(
                    kind: kind, value: viewModel.channelFilter(kind), isFocused: focusedItem == .filter(kind)
                )
            }
            icon("arrow.clockwise", .refresh, isEnabled: !epgCache.isRefreshing)
                .accessibilityLabel("Refresh guide")
                .accessibilityIdentifier("guide-refresh-button")
        }
        .frame(height: Self.height)
    }

    private func icon(_ systemImage: String, _ item: GuideHeaderItem, isEnabled: Bool = true) -> some View {
        Image(systemName: systemImage)
            .tvPill(
                isFocused: focusedItem == item,
                ink: isEnabled ? MidnightPalette.ink : MidnightPalette.inkFaint.opacity(0.4)
            )
    }
}
#endif
