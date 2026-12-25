//
//  SetupSection.swift
//  PVR Client
//
//  A group of fields of the server form: a form section on iOS, a card elsewhere
//

import SwiftUI

struct SetupSection<Content: View>: View {
    let title: String
    let systemImage: String
    let footer: String
    @ViewBuilder let content: Content

    var body: some View {
        #if os(iOS)
        Section { content } header: { Text(title) } footer: { Text(footer) }
        #else
        VStack(alignment: .leading, spacing: Theme.spacingMD) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .foregroundStyle(Theme.textSecondary)
            content
            Text(footer)
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(Theme.spacingMD)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusMD))
        #if os(tvOS)
        .focusSection()
        #endif
        #endif
    }
}
