//
//  TVFilterDrawer.swift
//  PVR Client
//
//  The options of a filter, under the page's header
//

import SwiftUI

#if os(tvOS)
struct TVFilterDrawer<Rows: View>: View {
    let kind: ChannelFilterKind
    @ViewBuilder let rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Select \(kind.title)")
                .midnightKicker(Theme.scaledFont(13))
                .foregroundStyle(MidnightPalette.accent)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) { rows }
            }
        }
        .padding(.horizontal, Theme.spacingLG)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MidnightPalette.railHead)
        .midnightRule(MidnightPalette.line)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
#endif
