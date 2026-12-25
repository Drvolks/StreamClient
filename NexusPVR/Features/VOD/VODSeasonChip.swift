//
//  VODSeasonChip.swift
//  PVR Client
//
//  One season in a series' season picker
//

import SwiftUI

#if DISPATCHERPVR
struct VODSeasonChip: View {
    let title: String
    let isSelected: Bool

    @Environment(\.isFocused) private var isFocused
    @Environment(\.colorScheme) private var colorScheme

    #if os(tvOS)
    private let font = Font.archivo(Theme.scaledFont(17), .extraBold)
    private let insets = EdgeInsets(top: 9, leading: 18, bottom: 9, trailing: 18)
    /// Elsewhere, keyboard focus has a ring of its own.
    private var isHighlighted: Bool { isFocused }
    #else
    private let font = Font.archivo(12.5, .extraBold)
    private let insets = EdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12)
    private let isHighlighted = false
    #endif

    var body: some View {
        Text(title)
            .font(font)
            .textCase(.uppercase)
            .foregroundStyle(
                isHighlighted ? MidnightPalette.selectedInk : isSelected ? MidnightPalette.fieldInk : MidnightPalette.ink
            )
            .padding(insets)
            .background {
                if isHighlighted {
                    Rectangle().fill(MidnightPalette.selectedBg)
                } else if isSelected {
                    Rectangle().fill(MidnightGradients.field(colorScheme))
                } else {
                    Rectangle().strokeBorder(MidnightPalette.line, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
#endif
