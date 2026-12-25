//
//  MidnightListSection.swift
//  PVR Client
//
//  A titled group of rows in a MidnightList
//

import SwiftUI

struct MidnightListSection<Content: View>: View {
    let title: String
    let meta: String
    @ViewBuilder let content: Content

    var body: some View {
        MidnightSectionHeader(title: title, meta: meta)
            #if os(iOS)
            .padding(.horizontal, 16)
            #endif
        content
    }
}
