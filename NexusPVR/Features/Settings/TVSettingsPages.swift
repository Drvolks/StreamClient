//
//  TVSettingsPages.swift
//  PVR Client
//
//  Settings on Apple TV: the index or the open category, and the popup over it
//

import SwiftUI

#if os(tvOS)
struct TVSettingsPages: View {
    let summary: (SettingsCategory) -> String

    @EnvironmentObject private var model: SettingsViewModel
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @Environment(\.requestSidebarFocus) private var requestSidebarFocus
    @FocusState private var focusedCategory: SettingsCategory?

    var body: some View {
        let popup = appState.settings.popup
        ZStack {
            page(appState.settings.category)
                .allowsHitTesting(popup == nil)
                .opacity(popup == nil ? 1 : 0.6)
            if let popup {
                TVSettingsPopupView(popup: popup) { appState.settings.popup = nil }
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.16), value: popup == nil)
        .onChange(of: appState.settings.category) { closed, opened in
            // Back from a category page lands on its row in the index.
            if opened == nil { DispatchQueue.main.async { focusedCategory = closed } }
        }
        .onExitCommand {
            if !appState.settings.goBack() { requestSidebarFocus() }
        }
        .onMoveCommand { direction in
            if direction == .left, popup == nil, !appState.settings.showsEventLog { requestSidebarFocus() }
        }
    }

    private func page(_ category: SettingsCategory?) -> some View {
        VStack(spacing: 0) {
            PageHeader(
                kicker: category == nil ? nil : "Settings",
                title: category?.title ?? "Settings",
                readout: category == nil ? "Version \(DiagnosticsInfo.appVersion)" : nil
            )
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let category {
                        SettingsCategoryRows(category: category)
                        Text(model.hint(for: category, client: client))
                            .font(.archivo(Theme.scaledFont(17)))
                            .foregroundStyle(MidnightPalette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 12)
                            .padding(.horizontal, 4)
                    } else {
                        ForEach(SettingsCategory.allCases, content: indexRow)
                    }
                }
                .id(category)
                .padding(Theme.spacingLG)
            }
        }
    }

    private func indexRow(_ category: SettingsCategory) -> some View {
        Button { appState.settings.category = category } label: {
            TVSettingsRowLabel(title: category.title, subtitle: summary(category), value: "")
        }
        .buttonStyle(TVMidnightButtonStyle())
        .focused($focusedCategory, equals: category)
        .accessibilityIdentifier(category.accessibilityIdentifier)
    }
}
#endif
