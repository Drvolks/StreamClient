//
//  PlayerPanelRowView.swift
//  nextpvr-apple-client
//
//  A row of the player's panel
//

import SwiftUI

struct PlayerPanelRowView: View {
    let row: PlayerPanelRow
    /// Whether the Siri Remote is on this row.
    let isFocused: Bool

    private var isChapter: Bool { row.time != nil }

    var body: some View {
        Button(action: row.choose) {
            HStack {
                if let icon = row.icon {
                    Label(row.title, systemImage: icon)
                        .font(Theme.playerPanelText)
                        .foregroundStyle(Theme.recording)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title)
                            .font(Theme.playerPanelText)
                            .foregroundStyle(.white)
                        if !row.detail.isEmpty {
                            Text(row.detail)
                                .font(Theme.playerPanelLabel)
                                .foregroundStyle(.gray)
                        }
                    }
                }
                Spacer()
                if let time = row.time {
                    Text(time.clockText)
                        .font(Theme.playerPanelLabel)
                        .foregroundStyle(.gray)
                } else if row.isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.vertical, isChapter ? 6 : 10)
            .padding(.horizontal, isChapter ? Theme.spacingSM : Theme.spacingMD)
            .background(
                background, in: RoundedRectangle(cornerRadius: isChapter ? Theme.cornerRadiusSM : Theme.radius(6))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(row.id)
    }

    private var background: Color {
        if isFocused { return .white.opacity(0.2) }
        return isChapter && row.isSelected ? Theme.accent.opacity(0.2) : .clear
    }
}

extension Theme {
    #if os(tvOS)
    static let playerPanelLabel = Font.headline
    static let playerPanelText = Font.headline
    static let playerPanelWidth: CGFloat = 480
    #elseif os(macOS)
    static let playerPanelLabel = Font.caption
    static let playerPanelText = Font.subheadline
    static let playerPanelWidth: CGFloat = 340
    #else
    static let playerPanelLabel = Font.caption
    static let playerPanelText = Font.subheadline
    static let playerPanelWidth: CGFloat = 320
    #endif
}
