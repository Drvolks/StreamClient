//
//  TVSearchPill.swift
//  PVR Client
//
//  A search field of a page's header, with its query
//

import SwiftUI

#if os(tvOS)
struct TVSearchPill: View {
    let prompt: String
    let text: String
    var maxWidth: CGFloat?
    var isFocused: Bool?

    var body: some View {
        Label(text.nonEmpty ?? prompt, systemImage: "magnifyingglass")
            .lineLimit(1)
            .frame(maxWidth: maxWidth, alignment: .leading)
            .tvPill(isFocused: isFocused, ink: text.isEmpty ? MidnightPalette.inkFaint : MidnightPalette.ink)
    }
}
#endif
