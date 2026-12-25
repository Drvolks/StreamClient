//
//  PlayerSeekBar.swift
//  nextpvr-apple-client
//
//  A bar to follow and move the position, with labels under it
//

import SwiftUI

struct PlayerSeekBar<Labels: View>: View {
    /// 0 to 1.
    let progress: Double
    let tint: Color
    /// Called while the handle is dragged, with where it is.
    var onDrag: ((Double) -> Void)?
    let onSeek: (Double) -> Void
    @ViewBuilder let labels: Labels

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geometry in
                let width = max(0, min(1, progress)) * geometry.size.width
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                        .frame(height: 4)
                    Rectangle()
                        .fill(tint)
                        .frame(width: width, height: 4)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .offset(x: width - 7)
                }
                .frame(height: 14)
                .contentShape(Rectangle())
                #if !os(tvOS)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { onDrag?(position(of: $0, in: geometry)) }
                        .onEnded { onSeek(position(of: $0, in: geometry)) }
                )
                #endif
            }
            .frame(height: 14)

            HStack { labels }
                .font(.caption)
                .foregroundStyle(.white)
                .monospacedDigit()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }

    #if !os(tvOS)
    private func position(of drag: DragGesture.Value, in geometry: GeometryProxy) -> Double {
        max(0, min(1, drag.location.x / geometry.size.width))
    }
    #endif
}
