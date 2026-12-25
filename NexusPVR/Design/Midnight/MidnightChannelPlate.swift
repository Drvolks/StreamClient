//
//  MidnightChannelPlate.swift
//  nextpvr-apple-client
//
//  A channel's logo on its plate. The name only shows when there is no logo.
//  Used by the guide column and the channel cards.
//

import SwiftUI

struct MidnightChannelPlate: View {
    let channel: Channel
    let iconURL: URL?
    let logoInsets: EdgeInsets
    /// Size of the name shown when there is no logo.
    let nameSize: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Rectangle().fill(MidnightGradients.channelPlate(colorScheme))

            CachedAsyncImage(url: iconURL) { image in
                image
                    .resizable()
                    .scaledToFit()
                    .padding(logoInsets)
            } placeholder: {
                #if os(macOS)
                ProgressView().controlSize(.small)
                #else
                ProgressView()
                #endif
            } fallback: {
                Text(channel.name)
                    .font(.archivo(nameSize, .extraBold))
                    .textCase(.uppercase)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(MidnightPalette.plateInk)
                    .padding(.horizontal, 12)
            }
        }
    }
}
