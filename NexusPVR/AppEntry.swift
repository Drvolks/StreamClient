//
//  AppEntry.swift
//  PVR Client
//
//  App entry point for iOS, iPadOS, tvOS, and macOS
//

import SwiftUI

@main
struct PVRApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var appState = AppState()
    @StateObject private var client = PVRClient()
    @StateObject private var epgCache = EPGCache()
    #if !os(tvOS)
    /// Offline downloads library — see `DownloadsView`. Not offered on tvOS,
    /// which has no meaningful local storage for it.
    @StateObject private var downloadManager = DownloadManager()
    #endif
    @StateObject private var session = SessionStarter()

    init() {
        AppState.prepareDemoMode()

        // Start watching the network path so the first stream of the session
        // already knows whether it's on cellular. NWPathMonitor reports the
        // current path shortly after start, not on demand.
        NetworkPathMonitor.shared.start()

        // Trigger iCloud sync on startup to pull latest data
        NSUbiquitousKeyValueStore.default.synchronize()

        // Ensure App Group has latest data for Top Shelf extension.
        // Both loads mirror the resolved value to the App Group on their own;
        // neither may re-publish it as if it were a fresh edit. `synchronize()`
        // above doesn't block, so a launch can still read a stale local copy,
        // and stamping that as new would clobber a newer value from another
        // device — `load()` alone keeps `updatedAt` intact so the timestamp
        // resolution still picks the real winner, and `saveLocally()` skips the
        // iCloud write entirely (ServerConfig has no timestamp to resolve with).
        _ = UserPreferences.load()
        ServerConfig.load().saveLocally()

        #if os(tvOS)
        // Seed the global the scaled fonts/metrics read (#107). AppState's
        // `didSet` mirror only fires on later changes, so the launch value
        // has to be written here, before the first view body runs.
        Theme.uiFontSize = UserPreferences.load().uiFontSize
        #endif

        // Start observing iCloud preference sync
        UserPreferences.startObservingSync {
            // Post notification when preferences change from another device
            NotificationCenter.default.post(name: .preferencesDidSync, object: nil)
        }

        // Topic keywords edited on another device, merged per keyword.
        if UserPreferences.demoStore == nil {
            TopicKeywordStore.startObservingSync {
                _ = UserPreferences.load()
                NotificationCenter.default.post(name: .preferencesDidSync, object: nil)
            }
        }

        #if DISPATCHERPVR
        // Recording and On Demand positions saved on another device (#183):
        // merge them in and refresh the pages showing them.
        if UserPreferences.demoStore == nil {
            RecordingPositionStore.startObservingSync {
                NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
            }
            VODProgressStore.startObservingSync {
                NotificationCenter.default.post(name: .vodProgressDidChange, object: nil)
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(client)
                .environmentObject(epgCache)
                .environmentObject(session)
                #if !os(tvOS)
                .environmentObject(downloadManager)
                .task {
                    downloadManager.appState = appState
                    await downloadManager.refresh()
                }
                #endif
                .tint(Theme.accent)
                #if !os(macOS)
                .ignoresSafeArea()
                #endif
                // Appearance override (#108). `nil` follows the device setting.
                .preferredColorScheme(appState.theme.colorScheme)
                #if os(tvOS)
                // UI font size (#107). Covers every semantic font in the
                // app; explicit point sizes are scaled by Theme's tv*
                // fonts. Reading `appState` here also re-renders the tree
                // when the setting changes, so it applies live.
                .dynamicTypeSize(appState.uiFontSize.dynamicTypeSize)
                #endif
                #if os(macOS)
                .onAppear { applyAppearance(appState.theme) }
                .onChange(of: appState.theme) { _, newTheme in applyAppearance(newTheme) }
                #endif
                .onReceive(NotificationCenter.default.publisher(for: .preferencesDidSync)) { _ in
                    appState.adopt(UserPreferences.load())
                }
                .onReceive(NotificationCenter.default.publisher(for: NSUbiquitousKeyValueStore.didChangeExternallyNotification)) { _ in
                    client.adoptSyncedConfig()
                }
                .onOpenURL { appState.open($0, using: client) }
                #if os(macOS)
                // A link goes to the window already open. Otherwise each one
                // opens another window, with a player of its own.
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
                #endif
                .onChange(of: scenePhase) { _, newPhase in
                    #if DISPATCHERPVR
                    syncPlaybackPositions(for: newPhase)
                    #endif
                    guard newPhase == .active else { return }
                    session.resume(client: client)
                }
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 800)
        #endif
    }

    #if os(macOS)
    /// Applies the theme to the AppKit layer so the title bar, menus and
    /// popovers follow the override too (#108).
    private func applyAppearance(_ theme: AppTheme) {
        NSApplication.shared.appearance = theme.nsAppearance
    }
    #endif

    #if DISPATCHERPVR
    /// Server copy of the playback positions (#199): fetch what other devices
    /// saved when the app comes back, and send a pending save before it is
    /// suspended.
    private func syncPlaybackPositions(for phase: ScenePhase) {
        guard client.isConfigured else { return }
        switch phase {
        case .active:
            Task { await client.positionSync.syncNow() }
        case .background:
            BackgroundWork.run("Position sync") { await client.positionSync.flush() }
        default:
            break
        }
    }
    #endif
}
