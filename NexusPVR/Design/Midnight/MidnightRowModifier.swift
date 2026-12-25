//
//  MidnightRowModifier.swift
//  PVR Client
//
//  The plate of a list row: a rule under it and a hover tint, or a tvOS cell
//  that inverts with the focus
//

import SwiftUI

struct MidnightRowModifier: ViewModifier {
    /// Whether it is on now: gets the accent bar, as in the guide.
    let isOnNow: Bool
    /// From the edges of the page, except on tvOS.
    let inset: CGFloat

    #if os(tvOS)
    @Environment(\.isFocused) private var isFocused
    #else
    @State private var isHovering = false
    #endif

    func body(content: Content) -> some View {
        #if os(tvOS)
        content
            .padding(EdgeInsets(top: 16, leading: 24, bottom: 16, trailing: 20))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isFocused ? MidnightPalette.selectedBg : MidnightPalette.cellRest)
            .overlay(alignment: .leading) {
                if isFocused || isOnNow {
                    Rectangle()
                        .fill(isFocused ? MidnightPalette.accent : MidnightPalette.accentSoft)
                        .frame(width: 6)
                }
            }
        #else
        content
            .padding(.horizontal, inset)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isHovering ? MidnightPalette.hoverTint : .clear)
            .overlay(alignment: .leading) {
                if isOnNow {
                    Rectangle().fill(MidnightPalette.accentSoft).frame(width: 4)
                }
            }
            .midnightRule()
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
        #endif
    }
}

extension View {
    func midnightRow(isOnNow: Bool = false, inset: CGFloat = Theme.Row.inset) -> some View {
        modifier(MidnightRowModifier(isOnNow: isOnNow, inset: inset))
    }
}
