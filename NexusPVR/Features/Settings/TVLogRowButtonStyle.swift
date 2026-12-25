//
//  TVLogRowButtonStyle.swift
//  PVR Client
//
//  Event Log rows and log blocks on tvOS, which have to be focusable: the
//  Siri Remote only scrolls a list by moving focus through it
//

import SwiftUI

#if os(tvOS)
struct TVLogRowButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cornerRadiusSM)
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.spacingMD)
            .padding(.vertical, Theme.spacingSM)
            .background(isFocused ? Theme.surfaceHighlight : Theme.surface.opacity(0.35), in: shape)
            .overlay { shape.stroke(isFocused ? Theme.accent : Color.clear, lineWidth: 2) }
            .scaleEffect(configuration.isPressed ? 0.99 : isFocused ? 1.01 : 1)
            .animation(.easeInOut(duration: 0.12), value: isFocused)
            .animation(.easeInOut(duration: 0.12), value: configuration.isPressed)
    }
}
#endif
