//
//  TVGuideRow.swift
//  PVR Client
//
//  A channel and its programs in the tvOS guide
//

import SwiftUI

#if os(tvOS)
struct TVGuideRow: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @ObservedObject var viewModel: GuideViewModel
    let channel: Channel
    /// Those on screen.
    let programs: [Program]
    let scale: GuideTimeScale
    /// Nil when the focus is on another row.
    let focusedColumn: Int?

    var body: some View {
        HStack(spacing: 0) {
            MidnightChannelPlate(
                channel: channel,
                iconURL: try? client.channelIconURL(channelId: channel.id),
                logoInsets: EdgeInsets(top: 14, leading: 30, bottom: 14, trailing: 24),
                nameSize: Theme.scaledFont(20)
            )
            .frame(width: Theme.channelColumnWidth, height: Theme.cellHeight)
            .overlay(alignment: .leading) {
                if focusedColumn != nil {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 6)
                }
            }
            .overlay(alignment: .trailing) { Rectangle().fill(MidnightPalette.line).frame(width: 1) }

            // Programs start and end while the guide is open.
            TimelineView(.everyMinute) { context in
                cells(at: context.date)
            }
            .frame(width: scale.width, height: Theme.cellHeight, alignment: .leading)
            .clipped()
        }
        .frame(height: Theme.cellHeight)
    }

    private func cells(at now: Date) -> some View {
        ZStack(alignment: .leading) {
            if programs.isEmpty {
                // Still a way to play the channel.
                Text(channel.name)
                    .font(.archivo(Theme.scaledFont(19), .extraBold))
                    .foregroundStyle(focusedColumn == 0 ? MidnightPalette.selectedInk : MidnightPalette.inkFaint)
                    .padding(.leading, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(focusedColumn == 0 ? MidnightPalette.selectedBg : .clear)
            }
            ForEach(Array(programs.enumerated()), id: \.element.id) { column, program in
                GuideProgramCell(
                    program: program,
                    width: scale.width(of: program),
                    now: now,
                    recording: viewModel.recording(of: program),
                    isCatchupAvailable: channel.hasCatchup(of: program),
                    matchedTopic: TopicMatcher.matchedKeyword(for: program, in: appState.topicKeywords),
                    isSelected: column == focusedColumn
                )
                .offset(x: scale.offset(of: program.startDate) + 1)
            }
        }
    }
}
#endif
