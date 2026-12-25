//
//  TVOSNavigation.swift
//  nextpvr-apple-client
//
//  Apple TV navigation: the sidebar gives way to the page once it has focus
//

import SwiftUI

#if os(tvOS)
struct TVOSNavigation: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @ObservedObject private var detailCoverGate = TVDetailCoverGate.shared
    @State private var sidebarEnabled = true
    @State private var preferences = UserPreferences.load()
    @FocusState private var focusedItem: SidebarItem?

    private var sections: [SidebarSection] {
        SidebarSection.all(appState: appState, epgCache: epgCache, preferences: preferences)
    }

    var body: some View {
        HStack(spacing: 0) {
            // Persistent left sidebar — hidden when content has focus
            if sidebarEnabled {
                TVOSSidebar(sections: sections, focusedItem: $focusedItem) {
                    sidebarEnabled = false
                    focusedItem = nil
                }
                .frame(width: 440)
                .focusSection()
                .transition(.move(edge: .leading))
            }

            TabPage(tab: appState.selectedTab) { GuideView() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.requestSidebarFocus, focusSidebar)
        }
        .animation(.easeInOut(duration: 0.25), value: sidebarEnabled)
        .background(.ultraThinMaterial)
        .onExitCommand(perform: rootExitHandler)
        .onAppear {
            focusedItem = currentItem
            preferences = .load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidSync)) { _ in
            preferences = .load()
        }
        .onChange(of: focusedItem) { _, newItem in
            if newItem == nil {
                // When sidebar loses focus, disable it so content can receive focus
                sidebarEnabled = false
                if appState.selectedTab == .channels {
                    appState.tvosChannelsFocusFirstRequest += 1
                }
            }
        }
        .fullScreenCover(isPresented: playerCoverBinding) { CurrentPlayerView() }
        .onReceive(NotificationCenter.default.publisher(for: .restoreFromPiP)) { _ in
            appState.isShowingPlayer = true
        }
    }

    /// The player cover's binding. It stays false while a detail page is on
    /// screen (`TVDetailCoverGate`): a detail page starts playback and then
    /// dismisses itself, and a player presented before that dismissal was
    /// torn down with it. SwiftUI writes `false` here only when the cover is
    /// dismissed by the system rather than by `stopPlayback()`; that goes into
    /// the playback session log.
    private var playerCoverBinding: Binding<Bool> {
        Binding(
            get: { appState.isShowingPlayer && !detailCoverGate.hasOpenCover },
            set: { isShowing in
                if !isShowing, appState.isShowingPlayer {
                    Dependencies.activePlayerSession.player?.recordAppEvent("Player cover dismissed by the system")
                }
                appState.isShowingPlayer = isShowing
            }
        )
    }

    /// A `nil` handler leaves the Back press unhandled so tvOS returns to
    /// the app launcher when the sidebar already has focus (#155).
    private var rootExitHandler: (() -> Void)? {
        let action = TVRootExitAction.resolve(
            selectedTab: appState.selectedTab, sidebarHasFocus: focusedItem != nil, settings: appState.settings
        )
        return switch action {
        case .goBackInSettings: { appState.settings.goBack() }
        case .focusSidebar: { focusSidebar() }
        case .exitToSystem: nil
        }
    }

    private func focusSidebar() {
        sidebarEnabled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            focusedItem = currentItem
        }
    }

    /// The sidebar row to focus for the page on screen.
    private var currentItem: SidebarItem {
        let tab = appState.selectedTab == .calendar ? .topics : appState.selectedTab
        return sections.first { $0.tab == tab }?.currentItem(in: appState) ?? .tab(tab)
    }
}
#endif
