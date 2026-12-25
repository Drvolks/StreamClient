//
//  MidnightProgressBar.swift
//  PVR Client
//
//  How much was watched, recorded or downloaded
//

import SwiftUI

struct MidnightProgressBar: View {
    let fraction: Double
    /// Nil fills it with the accent gradient.
    var fill: Color?
    /// Nil uses the row's.
    var track: Color?
    var width: CGFloat?
    var height: CGFloat = Theme.Row.barHeight

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.rowInk) private var ink

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(track ?? ink.track)
                Rectangle()
                    .fill(fill.map(AnyShapeStyle.init) ?? AnyShapeStyle(MidnightGradients.field(colorScheme)))
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(width: width, height: height)
    }
}

extension MidnightProgressBar {
    /// The bar of a part-watched row.
    static func watched(_ fraction: Double) -> some View {
        MidnightProgressBar(fraction: fraction, width: Theme.Row.barWidth)
            .padding(.top, 2)
            .accessibilityLabel("\(Int(fraction * 100)) percent watched")
    }
}
