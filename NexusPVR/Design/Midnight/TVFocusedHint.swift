//
//  TVFocusedHint.swift
//  PVR Client
//
//  What select does, on the focused row
//

import SwiftUI

#if os(tvOS)
struct TVFocusedHint: View {
    let text: String

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        if isFocused {
            Text(text)
                .midnightKicker(Theme.scaledFont(13))
                .foregroundStyle(MidnightPalette.selectedSub)
        }
    }
}
#endif
