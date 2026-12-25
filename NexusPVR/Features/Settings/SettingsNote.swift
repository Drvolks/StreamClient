//
//  SettingsNote.swift
//  PVR Client
//
//  A line of text among the Settings rows
//

import SwiftUI

struct SettingsNote: View {
    let text: String

    var body: some View {
        #if os(tvOS)
        Text(text)
            .font(.archivo(Theme.scaledFont(18)))
            .foregroundStyle(MidnightPalette.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(MidnightPalette.cellRest.opacity(0.6))
        #else
        Text(text)
            .font(.archivo(12.5))
            .foregroundStyle(MidnightPalette.inkSoft)
            .padding(.vertical, 12)
        #endif
    }
}
