//
//  GuideProgramCell.swift
//  nextpvr-apple-client
//
//  A program in the guide (Midnight): a plate when upcoming, faded once past,
//  the accent field while on air, inverted when selected. A topic match adds
//  its tag.
//

import SwiftUI

struct GuideProgramCell: View {
    let program: Program
    let width: CGFloat
    let now: Date
    var recording: Recording?
    var isCatchupAvailable = false
    /// The topic keyword this program matches, if any.
    var matchedTopic: String?
    var isSelected = false
    /// Pushes the text of a program on air to the visible leading edge.
    var textInset: CGFloat = 0

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    #if os(tvOS)
    private let titleSize = Theme.scaledFont(19)
    private let metaSize = Theme.scaledFont(15)
    private let insets = (leading: CGFloat(14), trailing: CGFloat(10))
    private let spacing: CGFloat = 5
    private let barWidth: CGFloat = 5
    /// What the times are written for: TV text is larger.
    private var timeWidth: CGFloat { width / 1.6 }
    private let showsBadges = true
    /// Narrow cells use one-letter badges.
    private var usesCompactBadges: Bool { width < 300 }
    private var usesCompactLiveBadge: Bool { usesCompactBadges }
    #else
    private let titleSize: CGFloat = 12.5
    private let metaSize: CGFloat = 10.5
    private let insets = (leading: CGFloat(10), trailing: CGFloat(16))
    private let spacing: CGFloat = 3
    private let barWidth: CGFloat = 4
    private var timeWidth: CGFloat { width - textInset }
    private var showsBadges: Bool { GuideCellTimeLabel.showsBadges(width: timeWidth) }
    private let usesCompactBadges = true
    private let usesCompactLiveBadge = false
    #endif

    private var isRecording: Bool {
        recording?.recordingStatus == .recording && program.isAiring(at: now)
    }

    private var tone: GuideCellTone {
        if isSelected { return .selected }
        if isRecording { return .recording }
        if program.isAiring(at: now) { return .airing }
        return now > program.endDate ? .past : .upcoming
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text(program.cleanName)
                .font(.archivo(titleSize, .extraBold))
                .foregroundStyle(tone.titleInk)
                .lineLimit(1)
            HStack(spacing: 5) {
                Text(GuideCellTimeLabel.text(start: program.startDate, end: program.endDate, width: timeWidth))
                    .midnightMeta(metaSize)
                    .foregroundStyle(tone.metaInk)
                    .lineLimit(1)
                    .layoutPriority(1)
                if showsBadges { badges }
            }
        }
        .padding(.leading, insets.leading + textInset)
        .padding(.trailing, insets.trailing)
        .frame(
            width: max(width - Theme.guideCellGap, 0), height: Theme.cellHeight - 1 - Theme.guideCellGap,
            alignment: .leading
        )
        .background { if isHovering { MidnightPalette.hoverTint } }
        .background(tone.fill(colorScheme))
        .overlay(alignment: .leading) { Rectangle().fill(tone.bar).frame(width: barWidth) }
        #if os(tvOS)
        .clipShape(Theme.guideCellShape)
        .scaleEffect(isSelected ? 1.02 : 1, anchor: .leading)
        .shadow(color: isSelected ? .black.opacity(0.35) : .clear, radius: 10, y: 4)
        .zIndex(isSelected ? 1 : 0)
        .animation(.easeInOut(duration: 0.14), value: isSelected)
        #else
        .overlay {
            if isHovering && !isSelected {
                Theme.guideCellShape.strokeBorder(MidnightPalette.accent.opacity(0.7), lineWidth: 1)
            }
        }
        .clipShape(Theme.guideCellShape)
        .contentShape(Theme.guideCellShape)
        .onHover { isHovering = $0 }
        #endif
    }

    /// Badges keep their natural size; a cell too narrow for all of them clips
    /// the last ones rather than squashing them.
    private var badges: some View {
        HStack(spacing: 5) {
            if program.shouldShowLiveBadge {
                StatusBadge.live(compact: usesCompactLiveBadge, onAccentField: tone == .airing)
            }
            if program.shouldShowNewBadge && !isCatchupAvailable { StatusBadge.new(compact: usesCompactBadges) }
            if recording != nil { StatusBadge.recording(isActive: isRecording, compact: usesCompactBadges) }
            if isCatchupAvailable { StatusBadge.catchup(compact: usesCompactBadges) }
            if let matchedTopic { TopicTag(topic: matchedTopic) }
        }
        .fixedSize()
    }
}
