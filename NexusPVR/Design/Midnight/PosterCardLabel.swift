//
//  PosterCardLabel.swift
//  PVR Client
//
//  The face of a PosterCard. It lights up under the pointer, and inverts with
//  the tvOS focus
//

import SwiftUI

struct PosterCardLabel: View {
    let card: PosterCard

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.rowInk) private var ink
    #if os(tvOS)
    @Environment(\.isFocused) private var isHighlighted
    private let titleSize = Theme.scaledFont(19)
    private let metaSize = Theme.scaledFont(14)
    private let badgeSize = Theme.scaledFont(14)
    private let symbolSize: CGFloat = 44
    private let inset: CGFloat = 14
    private let highlightWidth: CGFloat = 4
    #else
    @State private var isHighlighted = false
    private let titleSize: CGFloat = 15
    private let metaSize: CGFloat = 10.5
    private let badgeSize: CGFloat = 9
    private let symbolSize: CGFloat = 28
    private let inset: CGFloat = 12
    private let highlightWidth: CGFloat = 2
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            poster
            VStack(alignment: .leading, spacing: inset / 3) {
                Text(card.title)
                    .font(.archivo(titleSize, .extraBold))
                    .textCase(.uppercase)
                    .foregroundStyle(ink.primary)
                    #if os(tvOS)
                    .lineLimit(2, reservesSpace: true)
                    #else
                    .lineLimit(2)
                    #endif
                    .multilineTextAlignment(.leading)
                Text(card.meta)
                    .midnightMeta(metaSize)
                    .foregroundStyle(ink.secondary)
                    #if os(tvOS)
                    .lineLimit(1)
                    #else
                    .lineLimit(2)
                    #endif
            }
            .padding([.horizontal, .bottom], inset)
            .padding(.top, inset - 2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        #if os(tvOS)
        .background(isHighlighted ? MidnightPalette.selectedBg : MidnightPalette.cellRest)
        #else
        .background(MidnightPalette.cellRest)
        .onHover { isHighlighted = $0 }
        #endif
        .overlay {
            Rectangle().strokeBorder(
                isHighlighted ? MidnightPalette.accent : MidnightPalette.lineSoft,
                lineWidth: isHighlighted ? highlightWidth : 1
            )
        }
        .contentShape(Rectangle())
    }

    private var poster: some View {
        Rectangle()
            .fill(MidnightGradients.channelPlate(colorScheme))
            .aspectRatio(2 / 3, contentMode: .fit)
            // Laid over the plate: a wide image beside it would stretch the card.
            .overlay {
                if let posterURL = card.posterURL {
                    CachedAsyncImage(url: posterURL, maxPixels: ImageDecoder.posterPixels) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        ProgressView()
                    } fallback: {
                        symbol
                    }
                } else {
                    symbol
                }
            }
            .clipped()
            .overlay(alignment: .topTrailing) {
                if let badge = card.badge {
                    MidnightFieldChip(text: badge, size: badgeSize)
                        .padding(inset - 4)
                }
            }
    }

    private var symbol: some View {
        Image(systemName: card.placeholderSymbol)
            .font(.system(size: symbolSize, weight: .semibold))
            .foregroundStyle(MidnightPalette.plateInk.opacity(0.7))
    }
}
