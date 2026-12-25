//
//  MacGuideHeader.swift
//  nextpvr-apple-client
//
//  The macOS guide header: page title, day stepper, "Now" pill, topics
//  legend and the refresh / filter controls. The search field sits in the
//  trailing slot (see `MacGuideHeaderMetrics`).
//

#if os(macOS)
import SwiftUI

struct MacGuideHeader: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @ObservedObject var viewModel: GuideViewModel
    let onRefresh: () -> Void

    var body: some View {
        PageHeader(
            kicker: "Guide",
            title: epgCache.channelsTitle(group: viewModel.selectedGroupId, profile: viewModel.selectedProfileId),
            spacing: 12
        ) {
            // As the window narrows, shed the legend's label, the legend, then
            // the pill's "Now" label, before the title or day stepper give way.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { dayStepper; nowPill(showsLabel: true); topicsLegend(showsLabel: true) }
                HStack(spacing: 12) { dayStepper; nowPill(showsLabel: true); topicsLegend(showsLabel: false) }
                HStack(spacing: 12) { dayStepper; nowPill(showsLabel: true) }
                HStack(spacing: 12) { dayStepper; nowPill(showsLabel: false) }
                dayStepper
            }
            .layoutPriority(1)
        } trailing: {
            MacHeaderIconButton(systemImage: "arrow.clockwise", label: "Refresh guide", action: onRefresh)
                .disabled(epgCache.isRefreshing)
                .accessibilityIdentifier("guide-refresh-button")
            if !epgCache.filterKinds.isEmpty {
                FilterToggleButton(isShown: $viewModel.showFilters, isActive: viewModel.hasActiveFilters)
            }
            // Slot for the global search field drawn by MacOSNavigation.
            Color.clear.frame(width: MacGuideHeaderMetrics.searchWidth, height: 1)
        }
    }

    private func navigate(_ move: () -> Void) {
        viewModel.navigate(using: client, move)
    }

    private var dayStepper: some View {
        MacStepper(unit: "day", canGoBack: viewModel.canGoToPreviousDay) { offset in
            navigate(offset < 0 ? viewModel.previousDay : viewModel.nextDay)
        } label: {
            Text(viewModel.selectedDate, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                .font(.archivo(13, .extraBold))
                .textCase(.uppercase)
                .foregroundStyle(MidnightPalette.ink)
                .frame(minWidth: 108)
                .padding(.horizontal, 8)
        }
    }

    private func nowPill(showsLabel: Bool) -> some View {
        Button { navigate(viewModel.scrollToNow) } label: {
            TimelineView(.everyMinute) { context in
                HStack(spacing: 7) {
                    Image(systemName: "clock")
                        .font(.system(size: 11, weight: .bold))
                    if showsLabel { Text("Now") }
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.archivo(12.5, .extraBold))
                        .textCase(.uppercase)
                }
            }
        }
        .buttonStyle(MacHeaderPillStyle())
        .help("Jump to now")
        .accessibilityLabel("Jump to now")
        .accessibilityIdentifier("guide-now-button")
    }

    private func topicsLegend(showsLabel: Bool) -> some View {
        Button {
            appState.openSettings(.topics)
        } label: {
            MacTopicsLegend(showsLabel: showsLabel)
        }
        .buttonStyle(.plain)
        .help("Programs outlined in this color match your topics. Click to edit them.")
        .accessibilityLabel("Your topics")
        .fixedSize()
    }
}
#endif
