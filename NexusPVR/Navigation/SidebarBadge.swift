//
//  SidebarBadge.swift
//  nextpvr-apple-client
//
//  Counts and warnings beside a tab in the sidebar
//

import SwiftUI

struct SidebarBadge: View {
    @EnvironmentObject private var appState: AppState
    let tab: Tab

    var body: some View {
        HStack(spacing: 4) {
            #if os(tvOS)
            if tab == .recordings, appState.recordingsHasActive { dot(Theme.recording) }
            #else
            if tab == .downloads {
                count(appState.activeDownloadCount).accessibilityIdentifier("downloads-active-badge")
            }
            #if DISPATCHERPVR
            if tab == .stats {
                if appState.hasM3UErrors { dot(Theme.error) }
                count(appState.activeStreamCount)
            }
            #endif
            #endif
        }
    }

    private func dot(_ color: Color) -> some View {
        #if os(macOS)
        Circle().fill(color).frame(width: 8, height: 8)
        #else
        Circle().fill(color).frame(width: 10, height: 10)
        #endif
    }

    #if !os(tvOS)
    @ViewBuilder
    private func count(_ value: Int) -> some View {
        if value > 0 {
            Text("\(value)")
                #if os(macOS)
                .font(.caption2.bold())
                #else
                .font(.system(size: 11, weight: .bold))
                #endif
                .foregroundStyle(Theme.textOnAccent)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                #if os(macOS)
                .background(Theme.accent, in: Capsule())
                #else
                .background(Theme.accent)
                #endif
        }
    }
    #endif
}
