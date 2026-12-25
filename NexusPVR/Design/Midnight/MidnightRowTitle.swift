//
//  MidnightRowTitle.swift
//  PVR Client
//
//  The first line of a list row: the episode number, the title, then badges
//

import SwiftUI

struct MidnightRowTitle<Badges: View>: View {
    private let code: String?
    private let title: String
    private let badges: Badges

    @Environment(\.rowInk) private var ink

    init(code: String? = nil, _ title: String, @ViewBuilder badges: () -> Badges = { EmptyView() }) {
        self.code = code
        self.title = title
        self.badges = badges()
    }

    var body: some View {
        HStack(spacing: Theme.Row.titleSpacing) {
            if let code {
                Text(code)
                    .midnightMeta(Theme.Row.code, weight: .heavy)
                    .foregroundStyle(ink.accent)
                    .padding(.horizontal, Theme.Row.titleSpacing * 0.65)
                    .padding(.vertical, 2)
                    .background(ink.track, in: Theme.badgeShape)
                    .fixedSize()
            }
            Text(title).rowText(.title)
            badges
        }
    }
}
