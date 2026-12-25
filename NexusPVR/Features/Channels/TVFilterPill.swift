//
//  TVFilterPill.swift
//  PVR Client
//
//  Names a filter and what it is set to: "Group: Sports"
//

import SwiftUI

#if os(tvOS)
struct TVFilterPill: View {
    @EnvironmentObject private var epgCache: EPGCache
    let kind: ChannelFilterKind
    let value: Int?
    var isFocused: Bool?

    var body: some View {
        let name = epgCache.filterName(kind, value)
        HStack(spacing: 6) {
            Image(systemName: kind.systemImage)
            Text("\(kind.title): \(name ?? kind.allTitle)")
                .lineLimit(1)
        }
        .tvPill(isFocused: isFocused, ink: name == nil ? MidnightPalette.inkSoft : MidnightPalette.accentSoft)
    }
}
#endif
