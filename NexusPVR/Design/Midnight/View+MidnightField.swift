//
//  View+MidnightField.swift
//  PVR Client
//
//  The box around a text field
//

import SwiftUI

#if !os(tvOS)
extension View {
    func midnightField(isFocused: Bool = false) -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(MidnightPalette.inputBg)
            .overlay {
                Rectangle().strokeBorder(isFocused ? MidnightPalette.accent : MidnightPalette.line, lineWidth: 1)
            }
    }
}
#endif
