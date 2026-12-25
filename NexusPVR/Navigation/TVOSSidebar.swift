//
//  TVOSSidebar.swift
//  nextpvr-apple-client
//
//  The Apple TV sidebar
//

import SwiftUI

#if os(tvOS)
struct TVOSSidebar: View {
    @EnvironmentObject private var appState: AppState
    let sections: [SidebarSection]
    @FocusState.Binding var focusedItem: SidebarItem?
    let onSelect: () -> Void

    /// Width of the sidebar's icon column. Tracks the sidebar
    /// scale so the gutter tightens along with the icons rather than
    /// leaving them floating in a fixed 44pt slot.
    private var iconColumnWidth: CGFloat { Theme.scaledSidebarMetric(36) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(sections) { section in
                    if section.isHeader {
                        group(section)
                    } else {
                        tabRow(section.tab)
                    }
                }
            }
            .padding(.top, 40)
            .padding(.bottom, Theme.spacingXL)
            .padding(.horizontal, 20)
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Theme.surfaceHighlight)
                .frame(width: 1)
        }
        .background(.ultraThinMaterial)
    }

    private func button(_ item: SidebarItem, @ViewBuilder label: () -> some View) -> some View {
        Button {
            item.select(in: appState)
            onSelect()
        } label: {
            label().contentShape(Rectangle())
        }
        .buttonStyle(.card)
        .focused($focusedItem, equals: item)
        .accessibilityIdentifier(item.accessibilityIdentifier)
    }

    private func indicator(_ isSelected: Bool, width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: Theme.radius(2))
            .fill(isSelected ? Theme.accent : Color.clear)
            .frame(width: width, height: 22)
    }

    private func tabRow(_ tab: Tab) -> some View {
        let isSelected = appState.selectedTab == tab
        return button(.tab(tab)) {
            HStack(spacing: 14) {
                indicator(isSelected, width: 4)
                Image(systemName: tab.icon)
                    .font(.tvSidebarIcon)
                    .frame(width: iconColumnWidth, alignment: .center)
                    .foregroundStyle(isSelected ? Theme.accent : .secondary)
                Text(tab.label)
                    .font(.tvSidebarCompact)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.trailing, Theme.spacingMD)
            .padding(.vertical, 6)
        }
    }

    private func group(_ section: SidebarSection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Section header — plain HStack, aligned with sidebar rows
            HStack(spacing: 14) {
                indicator(false, width: 4)
                Image(systemName: section.tab.icon)
                    .font(section.tab == .recordings ? .tvSidebarRecordingIcon : .tvSidebarIcon)
                    .frame(width: iconColumnWidth, alignment: .center)
                Text(section.tab.label)
                    .font(.tvSidebarSection)
                SidebarBadge(tab: section.tab)
            }
            .foregroundStyle(.secondary)
            .padding(.vertical, 10)

            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                ForEach(section.rows, content: subRow)
            }
        }
        .padding(.top, Theme.spacingSM)
        .padding(.bottom, Theme.spacingXS)
    }

    private func subRow(_ row: SidebarRow) -> some View {
        button(row.item) {
            HStack(spacing: 10) {
                indicator(row.item.isSelected(in: appState), width: 3)
                Text(row.label)
                    .font(.tvSidebar)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .allowsTightening(true)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                Spacer()
                if case .topicKeyword(let keyword) = row.item, let count = appState.topicKeywordMatchCounts[keyword] {
                    Text("\(count)")
                        .font(.tvSidebarScaled(size: 16, weight: .medium))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
        }
        // Sub-rows have no icon; align with the parent row's text:
        // 4pt selection indicator + 14pt stack spacing + the icon column.
        .padding(.leading, 4 + 14 + iconColumnWidth)
    }
}
#endif
