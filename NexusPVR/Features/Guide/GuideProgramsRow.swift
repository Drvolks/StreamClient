//
//  GuideProgramsRow.swift
//  PVR Client
//
//  A channel's programs along the iOS and macOS guide
//

import SwiftUI

#if !os(tvOS)
struct GuideProgramsRow: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @ObservedObject var viewModel: GuideViewModel
    let channel: Channel
    let scale: GuideTimeScale
    /// Only the cells in there are built (#141); every one when nil. They are
    /// placed by offset, so leaving some out moves nothing.
    let rendered: Range<Date>?
    @Binding var detail: ProgramDetail?

    var body: some View {
        // Programs start and end while the guide is open.
        TimelineView(.everyMinute) { context in
            cells(at: context.date)
        }
        .frame(width: scale.width, height: Theme.cellHeight, alignment: .leading)
    }

    private func cells(at now: Date) -> some View {
        let programs = viewModel.visiblePrograms(for: channel)
        let shown = programs.filter { program in
            rendered.map { program.endDate > $0.lowerBound && program.startDate < $0.upperBound } ?? true
        }
        let visible = now.halfHourStart
        return ZStack(alignment: .leading) {
            Color.clear
            if programs.isEmpty {
                // Still a way to play the channel.
                Button {
                    viewModel.playLive(channel, in: appState, using: client)
                } label: {
                    Text(channel.name)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.leading, Theme.spacingMD)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            ForEach(shown) { program in
                cell(program, now: now, visible: visible)
                    .contextMenu {
                        GuideProgramMenu(
                            program: program, channel: channel, viewModel: viewModel,
                            appState: appState, client: client
                        ) { showDetail(of: program) }
                    }
                    .accessibilityIdentifier("guide-program-\(program.id)")
                    .offset(x: scale.offset(of: program.startDate))
            }
            GuideNowLine(scale: scale)
        }
    }

    private func cell(_ program: Program, now: Date, visible: Date) -> some View {
        let cell = GuideProgramCell(
            program: program,
            width: scale.width(of: program),
            now: now,
            recording: viewModel.recording(of: program),
            isCatchupAvailable: channel.hasCatchup(of: program),
            matchedTopic: TopicMatcher.matchedKeyword(for: program, in: appState.topicKeywords),
            isSelected: isShowingDetail(of: program),
            textInset: program.isAiring(at: now) ? scale.textInset(of: program, from: visible) : 0
        )
        #if os(macOS)
        return cell
            .onTapGesture { showDetail(of: program) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { showDetail(of: program) }
        #else
        return Button { showDetail(of: program) } label: { cell }
            .buttonStyle(.plain)
        #endif
    }

    /// On macOS a cell stays lit while its details are open.
    private func isShowingDetail(of program: Program) -> Bool {
        #if os(macOS)
        detail?.program.id == program.id && detail?.channel.id == channel.id
        #else
        false
        #endif
    }

    private func showDetail(of program: Program) {
        detail = viewModel.detail(of: program, on: channel)
    }
}
#endif
