//
//  TVFilterDrawerRow.swift
//  PVR Client
//
//  An option of a filter
//

import SwiftUI

#if os(tvOS)
struct TVFilterDrawerRow: View {
    let title: String
    /// Nil follows the button it labels. The guide moves its own focus.
    var isFocused: Bool?

    @Environment(\.isFocused) private var isButtonFocused

    var body: some View {
        let isFocused = isFocused ?? isButtonFocused
        Text(title)
            .lineLimit(1)
            .font(.archivo(Theme.scaledFont(18), .extraBold))
            .foregroundStyle(isFocused ? MidnightPalette.selectedInk : MidnightPalette.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isFocused ? MidnightPalette.selectedBg : MidnightPalette.cellRest)
            .overlay(alignment: .leading) {
                if isFocused {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 5)
                }
            }
    }
}
#endif
