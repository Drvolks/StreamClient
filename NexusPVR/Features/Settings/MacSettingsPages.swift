//
//  MacSettingsPages.swift
//  PVR Client
//
//  Settings on the Mac: the index beside the open category
//

import SwiftUI

#if os(macOS)
struct MacSettingsPages: View {
    let summary: (SettingsCategory) -> String

    @EnvironmentObject private var model: SettingsViewModel
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var colorScheme
    /// Reopened the next time.
    @SceneStorage("settings.category") private var lastCategory: SettingsCategory = .server

    private var category: SettingsCategory { appState.settings.category ?? lastCategory }

    var body: some View {
        HStack(spacing: 0) {
            index
            page.id(category)
        }
        .onChange(of: appState.settings.category, initial: true) { _, opened in
            if let opened { lastCategory = opened }
        }
    }

    private var index: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Settings")
                .midnightDisplay(28)
                .foregroundStyle(MidnightPalette.ink)
                .padding(EdgeInsets(top: 18, leading: 18, bottom: 14, trailing: 18))
                .frame(maxWidth: .infinity, alignment: .leading)
                .midnightRule(MidnightPalette.line)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(SettingsCategory.allCases) { category in
                        MacSettingsIndexRow(
                            category: category, summary: summary(category), isSelected: category == self.category
                        ) {
                            appState.settings.category = category
                        }
                    }
                }
            }
        }
        .frame(width: 300)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(MidnightPalette.railHead)
        .overlay(alignment: .trailing) {
            Rectangle().fill(MidnightPalette.line).frame(width: 1)
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(category.title)
                .midnightDisplay(38)
                .foregroundStyle(MidnightPalette.fieldInk)
                .padding(.horizontal, 30)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MidnightGradients.field(colorScheme))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SettingsCategoryRows(category: category)
                    SettingsHint(text: model.hint(for: category, client: client))
                        .padding(.top, Theme.spacingLG - 4)
                }
                .padding(.horizontal, 30)
                .padding(.top, Theme.spacingSM)
                .padding(.bottom, Theme.spacingXL)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(MidnightGradients.ground(colorScheme))
    }
}
#endif
