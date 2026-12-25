//
//  StatusBadge.swift
//  PVR Client
//
//  The small tags of a program or recording: NEW, LIVE, REC and CATCH-UP
//

import SwiftUI

struct StatusBadge: View {
    let label: String
    var ink: Color = .white
    let fill: Color
    /// Only the first letter, for tight spots (a guide cell where the word
    /// would wrap next to the times).
    var isCompact = false

    var body: some View {
        Text(isCompact ? String(label.prefix(1)) : label)
            .badgeLabel(compact: isCompact)
            .foregroundStyle(ink)
            .background(fill, in: Theme.badgeShape)
    }

    static func new(compact: Bool = false) -> Self {
        Self(label: "NEW", fill: Theme.success, isCompact: compact)
    }

    /// Flagged as airing live by the guide ("ᴸᶦᵛᵉ" in its title). On the
    /// accent field of an airing guide cell it inverts to the field ink, or it
    /// would vanish there.
    static func live(compact: Bool = false, onAccentField: Bool = false) -> Self {
        let (ink, fill) = onAccentField ? (Theme.accent, Theme.textOnAccent) : (Theme.textOnAccent, Theme.accent)
        return Self(label: "LIVE", ink: ink, fill: fill, isCompact: compact)
    }

    /// Dimmer for a recording that is only scheduled.
    static func recording(isActive: Bool, compact: Bool = false) -> some View {
        Self(label: "REC", fill: Theme.recording, isCompact: compact).opacity(isActive ? 1 : 0.6)
    }

    static func catchup(compact: Bool = false) -> Self {
        Self(label: "CATCH-UP", fill: Theme.catchup, isCompact: compact)
    }
}

extension View {
    /// Font and padding shared by the small status tags, so tags side by side
    /// are the same height. macOS and iOS use the Midnight badge type.
    func badgeLabel(compact: Bool = false) -> some View {
        #if os(tvOS)
        let label = font(.system(size: 9, weight: .bold))
        #else
        let label = midnightBadge(8.5)
        #endif
        return label
            .padding(.horizontal, compact ? 4 : 5)
            .padding(.vertical, 2)
    }
}
