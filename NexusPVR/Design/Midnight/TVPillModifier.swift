//
//  TVPillModifier.swift
//  PVR Client
//
//  A field of a page's header: outlined, filled when focused
//

import SwiftUI

#if os(tvOS)
struct TVPillModifier: ViewModifier {
    /// Nil follows the button it labels. The guide moves its own focus.
    var isFocused: Bool?
    var ink: Color = MidnightPalette.ink
    var fill: Color = .clear

    @Environment(\.isFocused) private var isButtonFocused

    func body(content: Content) -> some View {
        let isFocused = isFocused ?? isButtonFocused
        content
            .font(.archivo(Theme.scaledFont(17), .extraBold))
            .foregroundStyle(isFocused ? MidnightPalette.selectedInk : ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isFocused ? MidnightPalette.selectedBg : fill, in: MidnightControlShape())
            .overlay {
                MidnightControlShape().strokeBorder(isFocused ? Color.clear : MidnightPalette.line, lineWidth: 1)
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .animation(.easeInOut(duration: 0.14), value: isFocused)
    }
}

extension View {
    func tvPill(isFocused: Bool? = nil, ink: Color = MidnightPalette.ink, fill: Color = .clear) -> some View {
        modifier(TVPillModifier(isFocused: isFocused, ink: ink, fill: fill))
    }
}
#endif
