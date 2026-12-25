//
//  MidnightRowInk.swift
//  PVR Client
//
//  The colors of a row. A tvOS row inverts them while it has the focus
//

import SwiftUI

struct MidnightRowInk: Equatable {
    let isFocused: Bool

    var primary: Color { isFocused ? MidnightPalette.selectedInk : MidnightPalette.ink }
    var secondary: Color { isFocused ? MidnightPalette.selectedSub : MidnightPalette.inkSoft }
    var faint: Color { isFocused ? MidnightPalette.selectedSub : MidnightPalette.inkFaint }
    var accent: Color { isFocused ? MidnightPalette.selectedInk : MidnightPalette.accentSoft }
    var accentLine: Color { isFocused ? MidnightPalette.selectedInk : MidnightPalette.accent }
    var line: Color { isFocused ? MidnightPalette.selectedSub : MidnightPalette.line }
    /// Behind a progress bar or an episode number.
    var track: Color { isFocused ? MidnightPalette.selectedSub.opacity(0.22) : MidnightPalette.barSoft }
}

extension EnvironmentValues {
    var rowInk: MidnightRowInk {
        #if os(tvOS)
        MidnightRowInk(isFocused: isFocused)
        #else
        MidnightRowInk(isFocused: false)
        #endif
    }
}
