//
//  ChannelFilterPanel.swift
//  PVR Client
//
//  A row of pills per filter, under the page's header or toolbar
//

import SwiftUI

#if !os(tvOS)
struct ChannelFilterPanel: View {
    @EnvironmentObject private var epgCache: EPGCache
    static let rowHeight: CGFloat = 32

    let selection: (ChannelFilterKind) -> Int?
    let onSelect: (ChannelFilterKind, Int?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(epgCache.filterKinds.reversed(), id: \.self) { kind in
                HStack(spacing: 6) {
                    Text(kind.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 48, alignment: .leading)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(epgCache.filterOptions(kind)) { option in
                                pill(option, kind: kind)
                            }
                        }
                    }
                }
                .frame(height: Self.rowHeight)
            }
        }
        .padding(.horizontal, Theme.spacingMD)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func pill(_ option: ChannelFilterOption, kind: ChannelFilterKind) -> some View {
        let isSelected = selection(kind) == option.value
        return Button(option.value == nil ? "All" : option.name) { onSelect(kind, option.value) }
            .buttonStyle(.plain)
            .font(.caption.weight(.medium))
            .foregroundStyle(isSelected ? .white : Theme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(isSelected ? Theme.accent : Theme.surfaceHighlight, in: Capsule())
    }
}
#endif
