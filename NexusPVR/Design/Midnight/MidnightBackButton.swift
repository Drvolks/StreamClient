//
//  MidnightBackButton.swift
//  PVR Client
//
//  Goes back to the page a title was opened from (iPhone and iPad)
//

import SwiftUI

#if os(iOS)
struct MidnightBackButton: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "chevron.left")
                .font(.archivo(12.5, .extraBold))
                .textCase(.uppercase)
                .foregroundStyle(MidnightPalette.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .midnightOutline()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .padding(.top, 10)
    }
}
#endif
