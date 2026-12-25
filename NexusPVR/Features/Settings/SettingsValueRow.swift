//
//  SettingsValueRow.swift
//  PVR Client
//
//  A fact shown among the settings
//

import SwiftUI

struct SettingsValueRow: View {
    let title: String
    var subtitle: String?
    let value: String
    let identifier: String

    var body: some View {
        #if os(tvOS)
        // Information only, so not focusable.
        TVSettingsRowLabel(title: title, subtitle: subtitle) {
            Text(value)
                .font(.archivo(Theme.scaledFont(19), .extraBold))
                .foregroundStyle(MidnightPalette.accentSoft)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
        #else
        SettingsRow(title: title, subtitle: subtitle) {
            Text(verbatim: value)
                .midnightMeta(13, weight: .semibold)
                .foregroundStyle(MidnightPalette.ink)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier(identifier)
        }
        #endif
    }
}
