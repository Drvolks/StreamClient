//
//  MidnightActionStrip.swift
//  PVR Client
//
//  The row of small buttons of a list row or channel card
//

import SwiftUI

#if !os(tvOS)
struct MidnightActionStrip<Content: View>: View {
    /// Whether it spans the bottom of a card, instead of floating in a row.
    var isAttached = false
    @ViewBuilder let content: Content

    /// The strip's height, and the width of each cell in a row.
    #if os(iOS)
    static var cellSide: CGFloat { 40 }
    private let outline = MidnightPalette.line
    #else
    static var cellSide: CGFloat { 34 }
    private let outline = MidnightPalette.lineSoft
    #endif

    var body: some View {
        if isAttached {
            cells(width: nil)
                .midnightRule(edge: .top)
        } else {
            cells(width: Self.cellSide)
                .midnightOutline(RoundedRectangle(cornerRadius: Theme.stripRadius, style: .continuous), outline)
        }
    }

    private func cells(width: CGFloat?) -> some View {
        HStack(spacing: 0) {
            Group(subviews: content) { cells in
                ForEach(Array(cells.enumerated()), id: \.element.id) { index, cell in
                    if index > 0 {
                        Rectangle().fill(MidnightPalette.lineSoft).frame(width: 1)
                    }
                    cell.frame(width: width)
                }
            }
        }
        .frame(height: Self.cellSide)
    }
}
#endif
