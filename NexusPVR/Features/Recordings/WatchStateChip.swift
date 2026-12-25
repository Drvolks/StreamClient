//
//  WatchStateChip.swift
//  PVR Client
//
//  New, Resume or Watched
//

import SwiftUI

struct WatchStateChip: View {
    let state: RecordingWatchState

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.rowInk) private var ink

    var body: some View {
        switch state {
        case .new:
            MidnightChip(text: state.label, ink: ink.accent, line: ink.accentLine)
        case .watched:
            MidnightChip(text: state.label, ink: ink.secondary, line: ink.line)
        case .resume:
            MidnightChip(
                text: state.label, ink: MidnightPalette.fieldInk,
                fill: AnyShapeStyle(MidnightGradients.field(colorScheme))
            )
        }
    }
}
