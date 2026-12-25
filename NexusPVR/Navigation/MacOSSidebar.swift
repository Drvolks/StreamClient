//
//  MacOSSidebar.swift
//  nextpvr-apple-client
//
//  The Mac sidebar
//

import SwiftUI

#if os(macOS)
struct MacOSSidebar: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @State private var preferences = UserPreferences.load()

    var body: some View {
        List {
            ForEach(SidebarSection.all(appState: appState, epgCache: epgCache, preferences: preferences)) { section in
                if section.isHeader {
                    Section {
                        ForEach(section.rows, content: subRow)
                    } header: {
                        tabLabel(section.tab)
                            // Same ink as the plain top-level rows (Calendar, Downloads, …).
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.vertical, 2)
                            // Section headers sit shallower than list rows; this lines their icon
                            // and label up with the top-level rows' (whose 8pt highlight padding
                            // starts at the row edge).
                            .padding(.leading, 10)
                    }
                } else {
                    button(.tab(section.tab), color: Theme.textPrimary) {
                        tabLabel(section.tab)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .onAppear { preferences = .load() }
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidSync)) { _ in
            preferences = .load()
        }
    }

    private func tabLabel(_ tab: Tab) -> some View {
        HStack(spacing: 8) {
            Image(systemName: tab.icon)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 20)
            Text(tab.label)
                .font(.subheadline.weight(.semibold))
            Spacer()
            SidebarBadge(tab: tab)
        }
    }

    private func subRow(_ row: SidebarRow) -> some View {
        button(row.item, color: Theme.textSecondary) {
            HStack {
                Text(row.label)
                    .font(.subheadline)
                Spacer()
            }
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
        }
    }

    private func button(_ item: SidebarItem, color: Color, @ViewBuilder label: () -> some View) -> some View {
        let isSelected = item.isSelected(in: appState)
        return Button {
            item.select(in: appState)
        } label: {
            label()
                .foregroundStyle(isSelected ? Theme.accent : color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(item.accessibilityIdentifier)
    }
}
#endif
