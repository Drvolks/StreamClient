//
//  SettingsView.swift
//  PVR Client
//
//  Settings: an index of categories, and the page of the open one
//

import SwiftUI

struct SettingsView: View {
    @StateObject private var model = SettingsViewModel()
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            #if os(tvOS)
            NavigationStack { TVSettingsPages(summary: summary) }
            #elseif os(macOS)
            MacSettingsPages(summary: summary)
            #else
            NavigationStack(path: openCategories) { index }
            #endif
        }
        .environmentObject(model)
        .accessibilityIdentifier("settings-view")
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidSync)) { _ in model.reload() }
        #if DISPATCHERPVR
        .task { await client.ensureOutputProfilesLoaded() }
        .task {
            // What Server default would play (#204) is read again each time
            // Settings opens, so a change made in Dispatcharr shows up here.
            if await client.ensureHLSSupportProbed() == true {
                await client.refreshServerOutputFormat()
            }
        }
        #endif
        #if os(macOS)
        .background(Theme.background)
        #else
        .background(MidnightGradients.ground(colorScheme))
        #endif
    }

    private func summary(of category: SettingsCategory) -> String {
        model.summary(of: category, client: client, appState: appState, epgCache: epgCache)
    }

    #if os(iOS)
    private var openCategories: Binding<[SettingsCategory]> {
        Binding { appState.settings.category.map { [$0] } ?? [] } set: { appState.settings.category = $0.last }
    }

    private var index: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(SettingsCategory.allCases) { category in
                    NavigationLink(value: category) { indexRow(category) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(category.accessibilityIdentifier)
                }
                Text("Version \(DiagnosticsInfo.appVersion)")
                    .midnightMeta(10.5)
                    .foregroundStyle(MidnightPalette.inkFaint)
                    .frame(maxWidth: .infinity)
                    .padding(.top, Theme.spacingLG)
                    .padding(.bottom, 120)
            }
        }
        .background(MidnightGradients.ground(colorScheme))
        .navigationDestination(for: SettingsCategory.self, destination: page)
        .midnightNavigationTitle("Settings")
        .sidebarMenuToolbar()
    }

    private func indexRow(_ category: SettingsCategory) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(category.title)
                    .font(.archivo(17, .extraBold))
                    .foregroundStyle(MidnightPalette.ink)
                Text(summary(of: category))
                    .font(.archivo(12.5))
                    .foregroundStyle(MidnightPalette.inkSoft)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MidnightPalette.inkFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .midnightRule()
        .contentShape(Rectangle())
    }

    private func page(_ category: SettingsCategory) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SettingsCategoryRows(category: category)
                SettingsHint(text: model.hint(for: category, client: client))
                    .padding(.top, 16)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 120)
        }
        .background(MidnightGradients.ground(colorScheme))
        .midnightNavigationTitle(category.title, kicker: "Settings")
    }
    #endif
}

#Preview {
    SettingsView()
        .environmentObject(PVRClient())
        .environmentObject(AppState())
        .environmentObject(EPGCache())
        .preferredColorScheme(.dark)
}
