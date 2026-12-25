//
//  GuideChannelCell.swift
//  PVR Client
//
//  A channel in the pinned column; selecting it plays the channel
//

import SwiftUI

#if !os(tvOS)
struct GuideChannelCell: View {
    let channel: Channel
    let iconURL: URL?
    let action: () -> Void

    @State private var isHovering = false

    #if os(macOS)
    private let logoInsets = EdgeInsets(top: 12, leading: 22, bottom: 12, trailing: 22)
    private let nameSize: CGFloat = 13
    #else
    private let logoInsets = EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
    private let nameSize: CGFloat = 9
    #endif

    var body: some View {
        Button(action: action) {
            MidnightChannelPlate(channel: channel, iconURL: iconURL, logoInsets: logoInsets, nameSize: nameSize)
                .frame(width: Theme.channelColumnWidth, height: Theme.cellHeight)
                .overlay {
                    if isHovering {
                        Rectangle().strokeBorder(MidnightPalette.accent, lineWidth: 2)
                    }
                }
                .overlay(alignment: .trailing) { Rectangle().fill(MidnightPalette.line).frame(width: 1) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .onHover { isHovering = $0 }
        .help("Watch \(channel.name)")
        #endif
        .accessibilityLabel("Watch \(channel.name)")
        .accessibilityIdentifier("guide-channel-\(channel.id)")
    }
}
#endif
