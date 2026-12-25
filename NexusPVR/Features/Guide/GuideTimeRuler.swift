//
//  GuideTimeRuler.swift
//  PVR Client
//
//  The times over the guide, every 30 minutes. Its "Channel" corner stays over
//  the channel column.
//

import SwiftUI

#if !os(iOS)
struct GuideTimeRuler: View {
    let scale: GuideTimeScale
    /// How far the grid is scrolled, to keep the corner in place.
    var scrollOffset: CGFloat = 0

    #if os(tvOS)
    static var height: CGFloat { Theme.scaledMetric(40) }
    private let kickerSize = Theme.scaledFont(13)
    private let timeSize = Theme.scaledFont(15)
    private let cornerInset: CGFloat = 18
    private func label(_ time: Date) -> String { GuideCellTimeLabel.time(time) }
    #else
    static let height: CGFloat = 30
    private let kickerSize: CGFloat = 9.5
    private let timeSize: CGFloat = 11
    private let cornerInset: CGFloat = 12
    private func label(_ time: Date) -> String { time.formatted(.dateTime.hour().minute()) }
    #endif

    var body: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                ForEach(0..<Int(scale.hours * 2), id: \.self) { index in
                    HStack(spacing: 7) {
                        Rectangle().fill(MidnightPalette.line).frame(width: 1)
                        Text(label(scale.start.addingTimeInterval(Double(index) * 1800)))
                            .midnightMeta(timeSize)
                            .foregroundStyle(MidnightPalette.inkSoft)
                            .lineLimit(1)
                    }
                    .frame(width: scale.hourWidth / 2, height: Self.height, alignment: .leading)
                }
            }
            .padding(.leading, Theme.channelColumnWidth)

            GuideNowLine(scale: scale)
                .padding(.leading, Theme.channelColumnWidth)

            Text("Channel")
                .midnightKicker(kickerSize)
                .foregroundStyle(MidnightPalette.inkSoft)
                .padding(.leading, cornerInset)
                .frame(width: Theme.channelColumnWidth, height: Self.height, alignment: .leading)
                .background(MidnightPalette.railHead)
                .overlay(alignment: .trailing) { Rectangle().fill(MidnightPalette.line).frame(width: 1) }
                .offset(x: scrollOffset)
                .zIndex(1)
        }
        .frame(height: Self.height)
        .background(MidnightPalette.railHead)
        .midnightRule(MidnightPalette.line)
    }
}
#endif
