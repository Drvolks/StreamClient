//
//  MacTopicsLegend.swift
//  PVR Client
//
//  Names the color that outlines what matches a topic
//

import SwiftUI

#if os(macOS)
struct MacTopicsLegend: View {
    var showsLabel = true

    var body: some View {
        HStack(spacing: 7) {
            Rectangle()
                .fill(MidnightPalette.topic)
                .frame(width: 10, height: 10)
            if showsLabel {
                Text("Your topics")
                    .midnightKicker(9.5)
                    .foregroundStyle(MidnightPalette.ink)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: MacGuideHeaderMetrics.searchHeight)
        .midnightOutline()
        .contentShape(Rectangle())
    }
}
#endif
