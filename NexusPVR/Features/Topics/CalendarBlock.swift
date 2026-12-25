//
//  CalendarBlock.swift
//  nextpvr-apple-client
//
//  A program on the macOS Calendar timeline (Midnight), styled like a guide
//  cell: a plate when upcoming, faded once past, the accent field while on
//  air. The leading bar carries the topic's own colour.
//

#if !os(tvOS)
import SwiftUI

struct CalendarBlock: View {
    let program: Program
    let channel: Channel
    let topicColor: Color
    let height: CGFloat
    var isScheduled = false
    var isCatchupAvailable = false

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var isAiring: Bool { program.isCurrentlyAiring }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(program.cleanName)
                .font(.archivo(12, .extraBold))
                .foregroundStyle(titleInk)
                .lineLimit(height > 44 ? 2 : 1)
            if height > 36 {
                Text("\(GuideCellTimeLabel.text(start: program.startDate, end: program.endDate, width: GuideCellTimeLabel.fullWidth)) · \(channel.name)")
                    .midnightMeta(9.5)
                    .foregroundStyle(metaInk)
                    .lineLimit(1)
            }
            if height > 58, hasBadges {
                ViewThatFits(in: .horizontal) {
                    badges(compact: false)
                    badges(compact: true)
                }
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, 5)
        // Tight blocks (a short program right before another) keep their title line.
        .padding(.vertical, height > 24 ? 4 : 2)
        // The minimum keeps badges too wide for a week's column inside it.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(fill)
        .overlay(alignment: .leading) {
            Rectangle().fill(topicColor).frame(width: 4)
        }
        .overlay {
            if isHovering {
                Rectangle().strokeBorder(MidnightPalette.accent.opacity(0.7), lineWidth: 1)
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
    }

    @ViewBuilder
    private var fill: some View {
        if isAiring {
            MidnightGradients.airing(colorScheme)
        } else if program.hasEnded {
            MidnightPalette.cellPast
        } else {
            MidnightPalette.cellRest
        }
    }

    private var hasBadges: Bool {
        program.shouldShowLiveBadge || program.shouldShowNewBadge || isScheduled || isCatchupAvailable
    }

    private func badges(compact: Bool) -> some View {
        HStack(spacing: 4) {
            if program.shouldShowLiveBadge { StatusBadge.live(compact: compact) }
            if program.shouldShowNewBadge && !isCatchupAvailable { StatusBadge.new(compact: compact) }
            if isScheduled { StatusBadge.recording(isActive: isAiring, compact: compact) }
            if isCatchupAvailable { StatusBadge.catchup(compact: compact) }
        }
        .fixedSize()
    }

    private var titleInk: Color {
        if isAiring { return MidnightPalette.airingInk }
        if program.hasEnded { return MidnightPalette.cellPastInk }
        return MidnightPalette.cellRestInk
    }

    private var metaInk: Color {
        if isAiring { return MidnightPalette.airingInk.opacity(0.85) }
        if program.hasEnded { return MidnightPalette.cellPastInk }
        return MidnightPalette.cellRestSub
    }
}
#endif
