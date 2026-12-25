//
//  MidnightRowText.swift
//  PVR Client
//
//  Styles a line of a list row
//

import SwiftUI

struct MidnightRowText: ViewModifier {
    let style: MidnightRowTextStyle
    /// Nil keeps the style's own limit.
    var lines: Int?

    @Environment(\.rowInk) private var ink

    func body(content: Content) -> some View {
        switch style {
        case .title:
            content
                .font(.archivo(Theme.Row.title, .extraBold))
                .foregroundStyle(ink.primary)
                .lineLimit(lines ?? 1)
        case .meta:
            content
                .midnightMeta(Theme.Row.meta)
                .foregroundStyle(ink.secondary)
                .lineLimit(lines ?? 1)
        case .description:
            content
                .font(.archivo(Theme.Row.description))
                .foregroundStyle(ink.secondary)
                .lineLimit(lines ?? 2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: Theme.Row.descriptionWidth, alignment: .leading)
        case .note:
            content
                .midnightMeta(Theme.Row.note)
                .foregroundStyle(ink.faint)
        }
    }
}

extension View {
    func rowText(_ style: MidnightRowTextStyle, lines: Int? = nil) -> some View {
        modifier(MidnightRowText(style: style, lines: lines))
    }
}
