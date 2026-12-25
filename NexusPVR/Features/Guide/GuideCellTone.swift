//
//  GuideCellTone.swift
//  PVR Client
//
//  How a program's cell reads in the guide
//

import SwiftUI

enum GuideCellTone {
    /// Focused on tvOS; on macOS, its details are open.
    case selected
    case recording, airing, past, upcoming
}

extension GuideCellTone {
    func fill(_ colorScheme: ColorScheme) -> AnyShapeStyle {
        switch self {
        case .selected: AnyShapeStyle(MidnightPalette.selectedBg)
        case .recording: AnyShapeStyle(Theme.recording.opacity(0.3))
        case .airing: AnyShapeStyle(MidnightGradients.airing(colorScheme))
        case .past: AnyShapeStyle(MidnightPalette.cellPast)
        case .upcoming: AnyShapeStyle(MidnightPalette.cellRest)
        }
    }

    var titleInk: Color {
        switch self {
        case .selected: MidnightPalette.selectedInk
        case .airing: MidnightPalette.airingInk
        case .past: MidnightPalette.cellPastInk
        case .recording, .upcoming: MidnightPalette.cellRestInk
        }
    }

    var metaInk: Color {
        switch self {
        case .selected: MidnightPalette.selectedSub
        case .airing: MidnightPalette.airingInk.opacity(0.85)
        case .past: MidnightPalette.cellPastInk
        case .recording, .upcoming: MidnightPalette.cellRestSub
        }
    }

    /// The bar along the leading edge.
    var bar: Color {
        switch self {
        case .selected: MidnightPalette.accent
        case .airing: MidnightPalette.accentSoft
        case .recording, .past, .upcoming: .clear
        }
    }
}
