//
//  PlayerBusyNotice.swift
//  nextpvr-apple-client
//
//  "Buffering" and "Seeking" over the video
//

import SwiftUI

struct PlayerBusyNotice: View {
    let text: String

    var body: some View {
        VStack(spacing: Theme.spacingSM) {
            ProgressView()
                .scaleEffect(1.2)
                .tint(.white)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white)
        }
        .padding(Theme.spacingLG)
        .playerHUDGround()
    }
}
