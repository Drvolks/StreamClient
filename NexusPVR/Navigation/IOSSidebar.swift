//
//  IOSSidebar.swift
//  nextpvr-apple-client
//
//  The iPhone and iPad menu
//

import SwiftUI

#if os(iOS)
struct IOSSidebar: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    let safeArea: EdgeInsets
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Menu")
                    .midnightDisplay(20)
                    .foregroundStyle(MidnightPalette.ink)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 32, height: 32)
                }
            }
            .padding(.horizontal, Theme.spacingLG)
            .padding(.top, max(safeArea.top, Theme.spacingMD))
            .padding(.leading, safeArea.leading)
            .padding(.bottom, Theme.spacingMD)

            Divider().overlay(Theme.surfaceHighlight)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(SidebarSection.all(appState: appState, epgCache: epgCache, preferences: .load())) { section in
                        tabRow(section.tab)
                        ForEach(section.rows, content: subRow)
                    }
                }
                .padding(.vertical, Theme.spacingSM)
                .padding(.horizontal, Theme.spacingSM)
                .padding(.leading, safeArea.leading)
            }

            Spacer()
        }
        .padding(.bottom, safeArea.bottom)
    }

    @ViewBuilder
    private func tabRow(_ tab: Tab) -> some View {
        if tab == .recordings || tab.isVOD {
            // Only heads its rows
            tabLabel(tab, isSelected: false)
        } else {
            // Topics are managed in Settings
            let item: SidebarItem = tab == .topics ? .topicManage : .tab(tab)
            button(item) { tabLabel(tab, isSelected: item.isSelected(in: appState)) }
                .accessibilityIdentifier("tab-\(tab.rawValue)")
        }
    }

    private func subRow(_ row: SidebarRow) -> some View {
        button(row.item) {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28) // indent to align with parent icon
                Text(row.label)
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(row.item.isSelected(in: appState) ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.leading, Theme.spacingSM)
            .modifier(RowStyle(isSelected: row.item.isSelected(in: appState), verticalPadding: 10))
        }
        .accessibilityIdentifier(row.item.accessibilityIdentifier)
    }

    private func button(_ item: SidebarItem, @ViewBuilder label: () -> some View) -> some View {
        Button {
            item.select(in: appState)
            close()
        } label: { label() }
    }

    private func tabLabel(_ tab: Tab, isSelected: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: tab.icon)
                .font(.system(size: 18))
                .frame(width: 28)
            Text(tab.label)
                .font(.archivo(16, .extraBold))
            Spacer()
            SidebarBadge(tab: tab)
        }
        .foregroundStyle(MidnightPalette.ink)
        .modifier(RowStyle(isSelected: isSelected, verticalPadding: 14))
    }

    private struct RowStyle: ViewModifier {
        let isSelected: Bool
        let verticalPadding: CGFloat

        func body(content: Content) -> some View {
            content
                .padding(.horizontal, Theme.spacingLG)
                .padding(.vertical, verticalPadding)
                .background(isSelected ? MidnightPalette.cellRest : Color.clear)
                .overlay(alignment: .leading) {
                    if isSelected {
                        Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                    }
                }
        }
    }
}
#endif
