//
//  SettingsServerRows.swift
//  PVR Client
//
//  Settings > Server
//

import SwiftUI

struct SettingsServerRows: View {
    @EnvironmentObject private var model: SettingsViewModel
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    #if !os(tvOS)
    @State private var isConfirmingUnlink = false
    #endif

    var body: some View {
        #if os(tvOS)
        Button {
            appState.settings.popup = SettingsPopup(title: "Server", options: [
                SettingsPopupOption(title: "Unlink Server", isCurrent: true, isDestructive: true, select: unlink)
            ])
        } label: {
            TVSettingsRowLabel(title: client.config.displayAddress.nonEmpty ?? "Not configured", subtitle: publicAddress) {
                status
            }
        }
        .buttonStyle(TVMidnightButtonStyle())
        .accessibilityIdentifier("settings-server-row")
        positions
        TVCustomHostSettingsRow()
        #else
        SettingsRow(title: "Host") {
            Text(verbatim: client.config.displayAddress)
                .midnightMeta(14, weight: .heavy)
                .foregroundStyle(MidnightPalette.ink)
                .textSelection(.enabled)
        }
        #if DISPATCHERPVR
        SettingsValueRow(title: "Server Public IP", value: publicAddress ?? missingAddress, identifier: "env-public-ip-and-location")
        #endif
        SettingsRow(title: "Status") { status }
        positions
        CustomHostSettingsRows()
        SettingsRow(title: "Unlink this device", subtitle: Self.unlinkSubtitle) {
            Button("Unlink") { isConfirmingUnlink = true }
                .buttonStyle(MidnightOutlineButtonStyle(isDestructive: true))
                .accessibilityIdentifier("unlink-server-button")
        }
        .confirmationDialog("Unlink Server", isPresented: $isConfirmingUnlink, titleVisibility: .visible) {
            Button("Unlink", role: .destructive, action: unlink)
                .accessibilityIdentifier("confirm-unlink-button")
        } message: {
            Text("This will disconnect and forget the server. You'll need to set it up again.")
        }
        #endif
    }

    private func unlink() {
        model.unlinkServer(client: client, appState: appState)
    }

    @ViewBuilder
    private var status: some View {
        if client.isAuthenticated {
            #if os(tvOS)
            MidnightFieldChip(text: "Connected", size: Theme.scaledFont(14))
            #else
            MidnightFieldChip(text: "Connected")
            #endif
        } else {
            #if os(tvOS)
            Text("Not connected")
                .midnightBadge(Theme.scaledFont(14))
                .foregroundStyle(MidnightPalette.danger)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .midnightOutline(Theme.badgeShape, MidnightPalette.danger)
            #else
            Text("Not connected")
                .font(.archivo(12, .extraBold))
                .textCase(.uppercase)
                .foregroundStyle(MidnightPalette.danger)
            #endif
        }
    }

    /// Where recording and On Demand positions are kept (#199): on the server
    /// when it has the app-data endpoint, otherwise in iCloud only.
    @ViewBuilder
    private var positions: some View {
        #if DISPATCHERPVR
        if !client.config.isDemoMode {
            let isOnServer = client.syncsPositionsViaServer
            SettingsValueRow(
                title: "Playback Positions",
                subtitle: "Recording and On Demand positions follow your \(isOnServer ? "Dispatcharr login" : "Apple ID")",
                value: "Synced via \(isOnServer ? "server" : "iCloud")",
                identifier: "settings-position-sync"
            )
        }
        #endif
    }

    /// The server's public IP and location; only Dispatcharr reports them (#112).
    private var publicAddress: String? {
        #if DISPATCHERPVR
        appState.environmentAvailable ? appState.environmentSettings?.summary : nil
        #else
        nil
        #endif
    }

    #if DISPATCHERPVR && !os(tvOS)
    private var missingAddress: String {
        appState.environmentSettings == nil ? "Loading…" : "Not available on this server version"
    }
    #endif

    #if os(macOS)
    private static let unlinkSubtitle = "Forget this server on this Mac."
    #elseif os(iOS)
    private static let unlinkSubtitle = "Forget this server on this device."
    #endif
}
