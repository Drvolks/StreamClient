//
//  PlayerSubtitleOverlay.swift
//  nextpvr-apple-client
//
//  The subtitle, at the bottom of the video content (not the screen) so it
//  stays inside the video in portrait mode
//

import SwiftUI

struct PlayerSubtitleOverlay: View {
    let text: String
    /// Distance from the bottom of the video, larger while controls are there.
    let bottomInset: CGFloat

    var body: some View {
        let preferences = UserPreferences.load()
        GeometryReader { geo in
            let videoHeight = min(geo.size.height, geo.size.width / (16.0 / 9.0))
            let blackBarHeight = (geo.size.height - videoHeight) / 2
            label(size: preferences.subtitleSize.fontSize, showsBackground: preferences.subtitleBackground)
                .position(x: geo.size.width / 2, y: geo.size.height - blackBarHeight - bottomInset)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func label(size: CGFloat, showsBackground: Bool) -> some View {
        let base = Text(text)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
        let padding = EdgeInsets(
            top: Theme.spacingSM, leading: Theme.spacingLG, bottom: Theme.spacingSM, trailing: Theme.spacingLG
        )
        if showsBackground {
            base.padding(padding)
                .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: Theme.radius(4)))
        } else {
            base
                .shadow(color: .black, radius: 0, x: -1, y: -1)
                .shadow(color: .black, radius: 0, x: 1, y: -1)
                .shadow(color: .black, radius: 0, x: -1, y: 1)
                .shadow(color: .black, radius: 0, x: 1, y: 1)
                .shadow(color: .black, radius: 2, x: 0, y: 0)
                .padding(padding)
        }
    }
}
