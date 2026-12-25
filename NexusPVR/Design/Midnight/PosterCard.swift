//
//  PosterCard.swift
//  PVR Client
//
//  A movie or series in a grid: its poster over its name and a short note
//

import SwiftUI

struct PosterCard: View {
    let title: String
    let meta: String
    let posterURL: URL?
    /// Chip over the poster's top-right corner, e.g. "3 new".
    var badge: String?
    var placeholderSymbol = "rectangle.stack"
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PosterCardLabel(card: self)
        }
        #if os(tvOS)
        .buttonStyle(TVMidnightButtonStyle(focusScale: 1.04))
        #else
        .buttonStyle(.plain)
        #endif
        .accessibilityIdentifier(identifier)
    }
}
