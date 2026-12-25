//
//  MacHeaderPillStyle.swift
//  PVR Client
//
//  A pill in a macOS page's header; on the accent field, or plain
//

import SwiftUI

#if os(macOS)
struct MacHeaderPillStyle: ButtonStyle {
    var isFilled = true
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .midnightKicker(10.5)
            .foregroundStyle(isFilled ? MidnightPalette.fieldInk : MidnightPalette.ink)
            .padding(.horizontal, 12)
            .frame(height: MacGuideHeaderMetrics.searchHeight)
            // Closure form: a gradient background would bleed up into the title
            // bar's safe area.
            .background {
                if isFilled { Rectangle().fill(MidnightGradients.field(colorScheme)) }
            }
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .fixedSize()
    }
}
#endif
