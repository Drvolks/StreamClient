//
//  ChannelCardFrame.swift
//  PVR Client
//
//  The panel around a channel card, lit on tvOS when it has the focus
//

import SwiftUI

struct ChannelCardFrame: ViewModifier {
    #if os(tvOS)
    @Environment(\.isFocused) private var isFocused
    #else
    private let isFocused = false
    #endif

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
        content
            .background(MidnightPalette.cellRest)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    isFocused ? MidnightPalette.accent : MidnightPalette.lineSoft, lineWidth: isFocused ? 4 : 1
                )
            }
    }
}
