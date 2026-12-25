//
//  MacHeaderIconButton.swift
//  PVR Client
//
//  An icon in a page's header
//

import SwiftUI

#if os(macOS)
struct MacHeaderIconButton: View {
    let systemImage: String
    let label: String
    var tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .bold))
                .frame(width: 16, height: 16)
                .foregroundStyle(tint ?? MidnightPalette.ink)
        }
        .buttonStyle(MidnightOutlineButtonStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}
#endif
