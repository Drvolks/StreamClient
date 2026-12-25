//
//  MacOSNavigation.swift
//  nextpvr-apple-client
//
//  Mac navigation: a sidebar beside the page, or the player over the window
//

import SwiftUI

#if os(macOS)
struct MacOSNavigation: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    /// Lives above the player/navigation conditional so the selected guide day
    /// survives while PlayerView temporarily owns the whole macOS window.
    @StateObject private var guideViewModel = GuideViewModel()
    @StateObject private var search = GuideSearchViewModel()
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        Group {
            if appState.isShowingPlayer, appState.nowPlaying != nil {
                CurrentPlayerView()
            } else {
                NavigationSplitView {
                    MacOSSidebar()
                        .navigationSplitViewColumnWidth(min: 220, ideal: 240)
                } detail: {
                    page
                }
            }
        }
        .onChange(of: search.text) { search.search(in: epgCache) }
        .onChange(of: appState.selectedTab) {
            search.hideResults()
            #if DISPATCHERPVR
            appState.selectedCatchupChannel = nil
            #endif
        }
    }

    private var page: some View {
        NavigationStack {
            TabPage(tab: appState.selectedTab) {
                GuideView().environmentObject(guideViewModel)
            }
            // Opened from the window's stack: a page's own would leave them on
            // screen when another tab replaces it.
            .navigationDestination(isPresented: $appState.settings.showsEventLog) { EventLogView() }
            #if DISPATCHERPVR
            .navigationDestination(item: $appState.selectedCatchupChannel) { ChannelCatchupView(channel: $0) }
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Dismiss layer when dropdown showing
        .overlay {
            if search.showsResults {
                Color.black.opacity(0.01)
                    .onTapGesture { search.hideResults() }
            }
        }
        // Search field + dropdown in the guide header's trailing slot (guide
        // tab only). Applied before the inset modifier so both move together
        // in fullscreen.
        .overlay(alignment: .topTrailing) {
            if appState.selectedTab == .guide {
                VStack(alignment: .trailing, spacing: 6) {
                    GuideSearchField(search: search, isFocused: $isSearchFocused)
                        .frame(width: MacGuideHeaderMetrics.searchWidth)
                    if search.showsResults {
                        searchResults
                            .frame(width: 360)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.top, (MacGuideHeaderMetrics.height - MacGuideHeaderMetrics.searchHeight) / 2)
                .padding(.trailing, MacGuideHeaderMetrics.horizontalPadding)
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: search.showsResults)
            }
        }
        .modifier(MacOSDetailTopInsetModifier(tab: appState.selectedTab))
    }

    private var searchResults: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
        return GuideSearchResults(search: search)
            .background(MidnightPalette.railHead)
            .clipShape(shape)
            .overlay { shape.strokeBorder(MidnightPalette.line, lineWidth: 1) }
            .shadow(color: .black.opacity(0.25), radius: 16, x: 0, y: 2)
    }
}
#endif
