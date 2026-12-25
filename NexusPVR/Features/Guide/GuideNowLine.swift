//
//  GuideNowLine.swift
//  PVR Client
//
//  Marks the current time across the guide
//

import SwiftUI

struct GuideNowLine: View {
    let scale: GuideTimeScale
    #if os(tvOS)
    private let width: CGFloat = 3
    #else
    private let width: CGFloat = 2
    #endif

    var body: some View {
        TimelineView(.everyMinute) { context in
            if scale.contains(context.date) {
                Rectangle()
                    .fill(MidnightPalette.accent)
                    .frame(width: width)
                    .offset(x: scale.offset(of: context.date) - 1)
            }
        }
        .allowsHitTesting(false)
    }
}
