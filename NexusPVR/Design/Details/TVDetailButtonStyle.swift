//
//  TVDetailButtonStyle.swift
//  PVR Client
//
//  The actions of a program's or recording's details on tvOS
//

import SwiftUI

#if os(tvOS)
struct TVDetailButtonStyle: ButtonStyle {
    let isProminent: Bool
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, Theme.spacingLG)
            .padding(.vertical, Theme.spacingMD)
            .background(isProminent ? Theme.accent : Theme.surfaceElevated, in: MidnightControlShape())
            // White is unreadable on the cyan accent.
            .foregroundStyle(isProminent ? Theme.textOnAccent : Theme.textPrimary)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .overlay {
                MidnightControlShape().strokeBorder(isFocused ? MidnightPalette.ink : .clear, lineWidth: 3)
            }
            .scaleEffect(configuration.isPressed ? 0.98 : isFocused ? 1.02 : 1)
            .animation(.easeInOut(duration: 0.14), value: configuration.isPressed)
            .animation(.easeInOut(duration: 0.14), value: isFocused)
    }
}
#endif
