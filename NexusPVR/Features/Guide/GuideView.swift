//
//  GuideView.swift
//  nextpvr-apple-client
//
//  The guide page: its header and filters, and the grid of programs
//

import SwiftUI

struct GuideView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    #if os(tvOS)
    @StateObject private var viewModel = GuideViewModel()
    @State private var cursor = GuideCursor()
    #else
    @EnvironmentObject private var viewModel: GuideViewModel
    #endif
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @State private var detail: ProgramDetail?
    /// Captured when the player appears, before `stopPlayback()` clears its
    /// catch-up session. While true, nothing takes the guide back to now: it
    /// stays on the day and time the program was picked from.
    @State private var keepsPosition = false

    var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            MacGuideHeader(viewModel: viewModel, onRefresh: refresh)
            filterPanel
            #endif
            page.frame(maxHeight: .infinity)
        }
        #if os(iOS)
        .overlay(alignment: .top) { filterPanel }
        #endif
        .accessibilityIdentifier("guide-view")
        .background(MidnightGradients.ground(colorScheme))
        .programDetails($detail, onDismiss: reloadRecordings)
        .errorAlert($viewModel.actionError)
        .modifier(GuideFilterSync(viewModel: viewModel))
        .onChange(of: epgCache.isFullyLoaded, clampDay)
        .onChange(of: epgCache.earliestEPGDate, clampDay)
        .onChange(of: scenePhase) {
            if scenePhase == .active { becameActive() }
        }
        .onChange(of: appState.isShowingPlayer) { playerChanged() }
    }

    @ViewBuilder
    private var page: some View {
        let hasNoChannels = viewModel.channels.isEmpty
        if let error = epgCache.error {
            errorMessage(error)
        } else if !epgCache.isFullyLoaded {
            PageMessage.loading("Loading guide...")
        } else if hasNoChannels, let error = viewModel.error {
            errorMessage(error)
        } else if hasNoChannels, viewModel.hasLoaded {
            NoChannelsMessage(hasFilters: viewModel.hasActiveFilters || !viewModel.channelSearchText.isEmpty) {
                viewModel.channelSearchText = ""
                appState.filterGuide()
            }
            .exitsToSidebar()
        } else {
            #if os(tvOS)
            TVGuideGrid(viewModel: viewModel, cursor: $cursor, detail: $detail, onRefresh: refresh)
            #else
            GuideGrid(
                viewModel: viewModel, detail: $detail, topInset: filterPanelHeight,
                keepsPosition: keepsPosition, onRefresh: { await viewModel.refresh(using: client) }
            )
            #endif
        }
    }

    private func errorMessage(_ error: String) -> some View {
        PageMessage.error("Unable to load guide", detail: error, retry: refresh)
    }

    #if !os(tvOS)
    private var showsFilters: Bool {
        viewModel.showFilters && !epgCache.filterKinds.isEmpty
    }

    @ViewBuilder
    private var filterPanel: some View {
        if showsFilters {
            ChannelFilterPanel(selection: viewModel.channelFilter, onSelect: viewModel.selectChannelFilter)
        }
    }

    /// On iOS the panel lies over the grid, so the rows start below it.
    private var filterPanelHeight: CGFloat {
        #if os(iOS)
        showsFilters ? CGFloat(epgCache.filterKinds.count) * (ChannelFilterPanel.rowHeight + 4) + 8 : 0
        #else
        0
        #endif
    }
    #endif

    // MARK: - Updates

    private func refresh() {
        Task { await viewModel.refresh(using: client) }
    }

    private func reloadRecordings() {
        Task { await viewModel.reloadRecordings(using: client) }
    }

    private func clampDay() {
        if epgCache.isFullyLoaded { viewModel.clampSelectedDateToAvailableEPG() }
    }

    private func becameActive() {
        #if os(tvOS)
        // A stale guide is fetched again, as on the Channels page (#166).
        if epgCache.shouldRefreshOnActivation(using: client) { refresh() } else { reloadRecordings() }
        if !keepsPosition { cursor.returnToNow() }
        #else
        reloadRecordings()
        #endif
    }

    private func playerChanged() {
        if appState.isShowingPlayer {
            keepsPosition = appState.nowPlaying?.catchupSessionId != nil
            return
        }
        #if os(tvOS)
        // The player is a full-screen cover, which leaves scenePhase active.
        if !keepsPosition {
            cursor.returnToNow()
            viewModel.scrollToNow()
        }
        reloadRecordings()
        #endif
    }
}

#Preview {
    GuideView()
        .environmentObject(PVRClient())
        .environmentObject(AppState())
        .environmentObject(EPGCache())
        #if !os(tvOS)
        .environmentObject(GuideViewModel())
        #endif
        .preferredColorScheme(.dark)
}
