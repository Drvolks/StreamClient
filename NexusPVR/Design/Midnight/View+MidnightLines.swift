//
//  View+MidnightLines.swift
//  PVR Client
//
//  The rules and outlines that Midnight draws around things
//

import SwiftUI

extension View {
    /// A line along one edge.
    func midnightRule(
        _ color: Color = MidnightPalette.lineSoft, edge: VerticalEdge = .bottom, height: CGFloat = 1
    ) -> some View {
        overlay(alignment: edge == .bottom ? .bottom : .top) {
            Rectangle().fill(color).frame(height: height)
        }
    }

    /// Clips to `shape` and draws its outline.
    func midnightOutline(
        _ shape: some InsettableShape = MidnightControlShape(), _ color: Color = MidnightPalette.line
    ) -> some View {
        clipShape(shape).overlay { shape.strokeBorder(color, lineWidth: 1) }
    }
}
