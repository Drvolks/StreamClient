//
//  AccentButtonStyle.swift
//  PVR Client
//
//  Large button on the accent color, or on a plain plate for a lesser action
//

import SwiftUI

struct AccentButtonStyle: ButtonStyle {
    var isProminent = true
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    private var fill: Color {
        guard isProminent else { return Theme.surfaceElevated }
        return isEnabled ? Theme.accent : Theme.textTertiary
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, Theme.spacingLG)
            .padding(.vertical, Theme.spacingMD)
            .background(fill, in: MidnightControlShape())
            .foregroundStyle(isProminent ? Theme.textOnAccent : Theme.textPrimary)
            .scaleEffect(configuration.isPressed ? 0.95 : isFocused ? 1.05 : 1)
            .shadow(color: isFocused ? Theme.accent.opacity(0.6) : .clear, radius: isFocused ? 12 : 0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}
