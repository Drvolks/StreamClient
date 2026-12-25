//
//  MidnightChip.swift
//  PVR Client
//
//  A small state label (Failed, Scheduled, Up next…), filled or outlined
//

import SwiftUI

struct MidnightChip: View {
    let text: String
    let ink: Color
    var fill: AnyShapeStyle?
    var line: Color?

    var body: some View {
        let size = Theme.Row.chip
        Text(text)
            .midnightBadge(size)
            .foregroundStyle(ink)
            .padding(.horizontal, size * 0.8)
            .padding(.vertical, size / 3)
            .background { if let fill { Theme.badgeShape.fill(fill) } }
            .overlay { if let line { Theme.badgeShape.strokeBorder(line, lineWidth: 1) } }
    }
}

extension MidnightChip {
    static var recording: MidnightChip {
        MidnightChip(text: "Recording", ink: .white, fill: AnyShapeStyle(Theme.recording))
    }

    static var failed: MidnightChip {
        MidnightChip(text: "Failed", ink: MidnightPalette.danger, line: MidnightPalette.danger)
    }
}
