//
//  ChannelCardSummary.swift
//  PVR Client
//
//  A channel and what is on, as it reads on a card
//

import SwiftUI

struct ChannelCardSummary: View {
    let channel: Channel
    let iconURL: URL?
    let program: Program?
    /// Re-read once a minute by the page, so progress and "until" stay current.
    let now: Date
    var recording: Recording?
    var matchedTopic: String?
    /// Grows or shrinks the card's contents with its width at a fixed
    /// "Channels per Row" on tvOS (#177).
    var scale: CGFloat = 1

    #if os(tvOS)
    private let plateHeight = Theme.scaledMetric(96)
    private let logoInset = CGSize(width: 40, height: 14)
    private let insets = EdgeInsets(top: 12, leading: 16, bottom: 16, trailing: 16)
    private let plateNameSize = Theme.scaledFont(22)
    private let nameSize = Theme.scaledFont(21)
    private let programSize = Theme.scaledFont(17)
    private let metaSize = Theme.scaledFont(14)
    private let spacing: CGFloat = 8
    private let tagsHeight = Theme.scaledMetric(20)
    private let barHeight: CGFloat = 4
    #elseif os(macOS)
    private let plateHeight: CGFloat = 62
    private let logoInset = CGSize(width: 26, height: 10)
    private let insets = EdgeInsets(top: 10, leading: 12, bottom: 12, trailing: 12)
    private let plateNameSize: CGFloat = 13
    private let nameSize: CGFloat = 15
    private let programSize: CGFloat = 12
    private let metaSize: CGFloat = 9.5
    private let spacing: CGFloat = 7
    private let tagsHeight: CGFloat = 15
    private let barHeight: CGFloat = 3
    #else
    private let plateHeight: CGFloat = 64
    private let logoInset = CGSize(width: 26, height: 10)
    private let insets = EdgeInsets(top: 9, leading: 11, bottom: 11, trailing: 11)
    private let plateNameSize: CGFloat = 13
    private let nameSize: CGFloat = 14
    private let programSize: CGFloat = 12.5
    private let metaSize: CGFloat = 10
    private let spacing: CGFloat = 5
    private let tagsHeight: CGFloat = 15
    private let barHeight: CGFloat = 3
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MidnightChannelPlate(
                channel: channel,
                iconURL: iconURL,
                logoInsets: EdgeInsets(
                    top: logoInset.height * scale, leading: logoInset.width * scale,
                    bottom: logoInset.height * scale, trailing: logoInset.width * scale
                ),
                nameSize: plateNameSize * scale
            )
            .frame(height: plateHeight * scale)

            VStack(alignment: .leading, spacing: spacing * scale) {
                // On its own line, so tags never shorten it.
                Text(channel.name)
                    .font(.archivo(nameSize * scale, .extraBold))
                    .textCase(.uppercase)
                    .foregroundStyle(MidnightPalette.ink)
                    .lineLimit(1)
                tags
                Text(program?.cleanName ?? "No program info")
                    .font(.archivo(programSize * scale))
                    .foregroundStyle(program == nil ? MidnightPalette.inkFaint : MidnightPalette.cellRestSub)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                // Hidden rather than left out, to keep cards without EPG data
                // level with the others.
                Group {
                    MidnightProgressBar(
                        fraction: program?.progress(at: now) ?? 0,
                        track: MidnightPalette.barSoft,
                        height: barHeight * scale
                    )
                    Text(program.map { "until \(GuideCellTimeLabel.time($0.endDate))" } ?? " ")
                        .midnightMeta(metaSize * scale)
                        .foregroundStyle(MidnightPalette.inkFaint)
                }
                .opacity(program == nil ? 0 : 1)
            }
            .padding(EdgeInsets(
                top: insets.top * scale, leading: insets.leading * scale,
                bottom: insets.bottom * scale, trailing: insets.trailing * scale
            ))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    /// Fixed height, so cards stay level whether or not they carry tags.
    private var tags: some View {
        HStack(spacing: 5) {
            if program?.shouldShowLiveBadge == true { StatusBadge.live() }
            if program?.shouldShowNewBadge == true { StatusBadge.new() }
            if let recording { StatusBadge.recording(isActive: recording.recordingStatus == .recording) }
            if let matchedTopic { TopicTag(topic: matchedTopic) }
        }
        .frame(height: tagsHeight, alignment: .leading)
    }
}
