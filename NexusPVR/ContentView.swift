//
//  ContentView.swift
//  PVR Client
//
//  The setup screen until a server is configured, then the app
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var epgCache: EPGCache
    @EnvironmentObject private var session: SessionStarter
    @Environment(\.scenePhase) private var scenePhase
    /// Shown in the server form.
    @State private var editedConfig: ServerConfig?
    @State private var isCheckingCloud = true

    var body: some View {
        Group {
            if isCheckingCloud {
                ProgressView()
            } else if client.isConfigured {
                NavigationRouter()
            } else {
                SetupView { editedConfig = $0 }
            }
        }
        .streamPreparingOverlay()
        #if os(tvOS)
        .fullScreenCover(item: $editedConfig, content: ServerConfigView.init)
        #else
        .sheet(item: $editedConfig, content: ServerConfigView.init)
        #endif
        .task {
            // Give iCloud a moment to sync, then check for config. No server is
            // also the state right after an unlink: the config just removed
            // would come straight back from the sync queue.
            try? await Task.sleep(for: .milliseconds(500))
            let saved = ServerConfig.load()
            if saved.isConfigured && !client.isConfigured && !ServerConfig.wasExplicitlyUnlinked {
                client.updateConfig(saved)
            }
            // Show the UI right away: signing in doesn't block it.
            isCheckingCloud = false
            startSession()
        }
        .errorAlert($appState.actionError)
        .alert("Sign-in Failed", isPresented: $session.signInError.isPresent(), presenting: session.signInError) { _ in
            Button("Update Server Settings") { editedConfig = client.config }
            Button("Dismiss", role: .cancel) {}
        } message: { message in
            Text(message)
        }
        .onChange(of: client.config.serverIdentity) {
            // Another server or other credentials (e.g. corrected after a
            // 401): start over. Keyed on the server identity: a custom host
            // edit only reroutes requests, and restarting here would cancel
            // the load in flight, leaving the guide empty (#165).
            epgCache.invalidate()
            session.cancel()
            if client.isConfigured { startSession() } else { editedConfig = nil }
        }
        .onChange(of: scenePhase) { _, phase in
            // The start gives up after its retries (e.g. the Apple TV network
            // is not up yet), leaving the guide waiting on an EPG that is never
            // loaded (#179). Try again when the app comes back, and as soon as
            // any sign-in succeeds.
            if phase == .active { startSession() }
        }
        .onChange(of: client.isAuthenticated) { _, isAuthenticated in
            if isAuthenticated { startSession() }
        }
    }

    private func startSession() {
        guard client.isConfigured, !isCheckingCloud else { return }
        session.start(client: client, isLoaded: epgCache.hasLoaded || epgCache.isLoading) {
            #if DISPATCHERPVR
            if let level = try? await client.fetchUserLevel() {
                appState.userLevel = level
                client.useOutputEndpoints = level < 1
            }
            guard !Task.isCancelled else { return }
            #endif
            await epgCache.loadData(using: client)
        }
    }
}

#Preview("Configured") {
    ContentView()
        .environmentObject(AppState())
        .environmentObject(PVRClient(config: ServerConfig(host: "192.168.1.100", port: 8866, pin: "1234")))
        .environmentObject(EPGCache())
        .environmentObject(SessionStarter())
        .preferredColorScheme(.dark)
}

#Preview("Not Configured") {
    ContentView()
        .environmentObject(AppState())
        .environmentObject(PVRClient())
        .environmentObject(EPGCache())
        .environmentObject(SessionStarter())
        .preferredColorScheme(.dark)
}
