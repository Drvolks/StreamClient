//
//  StateChip.swift
//  PVR Client
//
//  The state of a stream or an M3U account
//

import SwiftUI

#if DISPATCHERPVR && !os(tvOS)
struct StateChip: View {
    let state: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let label = Text(state.replacingOccurrences(of: "_", with: " ")).badgeLabel()
        switch state {
        case "streaming", "active":
            label
                .foregroundStyle(MidnightPalette.fieldInk)
                .background { Theme.badgeShape.fill(MidnightGradients.field(colorScheme)) }
        case "error":
            label
                .foregroundStyle(MidnightPalette.danger)
                .midnightOutline(Theme.badgeShape, MidnightPalette.danger)
        default:
            label
                .foregroundStyle(MidnightPalette.inkSoft)
                .midnightOutline(Theme.badgeShape)
        }
    }
}
#endif
