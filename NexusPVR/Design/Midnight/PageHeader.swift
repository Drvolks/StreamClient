//
//  PageHeader.swift
//  PVR Client
//
//  Header of a macOS or tvOS page (Midnight): a kicker over the title, a
//  short readout, then the page's controls
//

import SwiftUI

#if !os(iOS)
struct PageHeader<Accessory: View, Trailing: View>: View {
    private let kicker: String?
    private let title: String
    private let readout: String?
    private let spacing: CGFloat
    private let accessory: Accessory
    private let trailing: Trailing

    #if os(tvOS)
    private let kickerSize = Theme.scaledFont(13)
    private let titleSize = Theme.scaledFont(30)
    #else
    private let kickerSize: CGFloat = 10
    private let titleSize: CGFloat = 27
    #endif

    /// `accessory` follows the title; `trailing` sits at the far edge.
    init(
        kicker: String?,
        title: String,
        readout: String? = nil,
        spacing: CGFloat = 14,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() },
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.kicker = kicker
        self.title = title
        self.readout = readout
        self.spacing = spacing
        self.accessory = accessory()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: spacing) {
            VStack(alignment: .leading, spacing: 1) {
                if let kicker {
                    Text(kicker)
                        .midnightKicker(kickerSize)
                        .foregroundStyle(MidnightPalette.accent)
                }
                Text(title)
                    .midnightDisplay(titleSize)
                    .foregroundStyle(MidnightPalette.ink)
                    .lineLimit(1)
            }
            .fixedSize()

            if let readout {
                Text(readout)
                    #if os(tvOS)
                    .midnightMeta(Theme.scaledFont(15))
                    #else
                    .midnightKicker(9.5)
                    #endif
                    .foregroundStyle(MidnightPalette.inkSoft)
                    .lineLimit(1)
                    .fixedSize()
            }

            accessory

            Spacer(minLength: Theme.spacingSM)

            trailing
        }
        #if os(tvOS)
        .padding(.horizontal, Theme.spacingLG)
        .frame(minHeight: 78)
        #else
        .padding(.horizontal, MacGuideHeaderMetrics.horizontalPadding)
        .frame(height: MacGuideHeaderMetrics.height)
        #endif
        .background(MidnightPalette.railHead.opacity(0.55))
        .midnightRule(MidnightPalette.line)
    }
}
#endif
