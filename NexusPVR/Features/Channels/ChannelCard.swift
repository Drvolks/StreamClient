//
//  ChannelCard.swift
//  PVR Client
//
//  A channel with what can be done with the program on now
//

import SwiftUI

#if !os(tvOS)
struct ChannelCard: View {
    let summary: ChannelCardSummary
    /// Whether "watch from the beginning" can play anything right now.
    let canStartOver: Bool
    let showsRecord: Bool
    let onWatch: () -> Void
    let onStartOver: () -> Void
    let onRecord: () -> Void
    let onInfo: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            summary
                .onTapGesture(count: 2, perform: onWatch)
                .help("Double-click to watch \(summary.channel.name)")
            #else
            Button(action: onWatch) { summary }
                .buttonStyle(.plain)
                .accessibilityIdentifier(identifier)
            #endif
            actions
        }
        .modifier(ChannelCardFrame())
        #if os(macOS)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        #endif
    }

    private var identifier: String { "channel-card-\(summary.channel.id)" }

    private var actions: some View {
        let hasProgram = summary.program != nil
        let isSet = summary.recording != nil
        return MidnightActionStrip(isAttached: true) {
            MidnightActionCell(systemImage: "play.fill", help: "Watch", action: onWatch)
            #if DISPATCHERPVR
            MidnightActionCell(
                systemImage: "gobackward", help: "Watch from the beginning",
                isEnabled: canStartOver, action: onStartOver
            )
            #endif
            if showsRecord {
                MidnightActionCell(
                    systemImage: isSet ? "record.circle.fill" : "record.circle",
                    help: isSet ? "Cancel recording" : "Record",
                    isEnabled: hasProgram, action: onRecord
                )
            }
            MidnightActionCell(systemImage: "info.circle", help: "Info", isEnabled: hasProgram, action: onInfo)
        }
    }
}
#endif
