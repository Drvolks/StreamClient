//
//  NavigationRouter.swift
//  nextpvr-apple-client
//
//  Platform-adaptive navigation
//

import SwiftUI

struct NavigationRouter: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var client: PVRClient

    var body: some View {
        Group {
            #if os(macOS)
            MacOSNavigation()
            #elseif os(tvOS)
            TVOSNavigation()
            #else
            IOSNavigation()
            #endif
        }
        .task {
            if appState.showsRecordings { appState.startRecordingsActivityPolling(client: client) }
            #if DISPATCHERPVR
            if appState.userLevel >= 1 { startServerPolling() }
            #endif
        }
        .onChange(of: appState.showsRecordings) { _, shows in
            if shows {
                appState.startRecordingsActivityPolling(client: client)
            } else {
                appState.stopRecordingsActivityPolling(clearing: true)
            }
        }
        #if DISPATCHERPVR
        .task {
            await appState.refreshVODAvailability(client: client)
        }
        .task {
            // Positions kept in the server's app data (#199): pick up what
            // other devices saved, then send each new save shortly after.
            client.positionSync.start()
            await client.positionSync.syncNow()
        }
        .onChange(of: appState.userLevel) { _, level in
            // The level arrives once sign-in settles; ask again in case the
            // first request went out before it.
            Task { await appState.refreshVODAvailability(client: client) }
            if level >= 1 {
                startServerPolling()
            } else {
                appState.stopStreamCountPolling()
                appState.activeStreamCount = 0
                appState.hasM3UErrors = false
                appState.stopEnvironmentSettingsRefresh()
                appState.environmentSettings = nil
            }
        }
        #endif
        .onChange(of: appState.selectedTab) { _, tab in
            if tab != .settings { appState.settings = SettingsNavigation() }
        }
        .onAppear {
            appState.topicKeywords = UserPreferences.load().keywords
        }
        .onReceive(NotificationCenter.default.publisher(for: .recordingsDidChange)) { _ in
            Task { await appState.refreshRecordingsActivity(client: client) }
        }
        .onDisappear {
            appState.stopRecordingsActivityPolling()
            #if DISPATCHERPVR
            appState.stopStreamCountPolling()
            #endif
        }
    }

    #if DISPATCHERPVR
    private func startServerPolling() {
        appState.startStreamCountPolling(client: client)
        appState.startEnvironmentSettingsRefresh(client: client)
    }
    #endif
}

#Preview {
    NavigationRouter()
        .environmentObject(AppState())
        .environmentObject(PVRClient())
        .environmentObject(EPGCache())
}
