//
//  GuideGrid.swift
//  PVR Client
//
//  The iOS and macOS guide: channels down, time across, scrolling both ways.
//  Channels stay in place by countering the horizontal scroll, so that a single
//  lazy stack holds every row.
//

import SwiftUI

#if !os(tvOS)
struct GuideGrid: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var viewModel: GuideViewModel
    @Binding var detail: ProgramDetail?
    /// Room left above the rows.
    let topInset: CGFloat
    /// Whether to stay where a catch-up program was picked from.
    let keepsPosition: Bool
    let onRefresh: () async -> Void

    @State private var position = ScrollPosition()
    @State private var offset: CGFloat = 0
    @State private var viewport = CGSize.zero
    @State private var leadingSafeArea: CGFloat = 0
    /// Nil until the scroll view has a size: every program is drawn until
    /// then, so the grid is never blank at first (#141).
    @State private var rendered: Range<Date>?
    @State private var target: Date?
    @State private var hasOpened = false
    @State private var scrolling: Task<Void, Never>?

    #if os(macOS)
    private let rowSpacing: CGFloat = 0
    /// What stays visible before the time scrolled to.
    private let leadIn = Theme.spacingLG
    /// The Mac guide is rebuilt after the player, which owns the whole window
    /// meanwhile: it goes back to the catch-up program that was playing.
    private var returnTime: Date? { appState.catchupGuideReturnTime }
    #else
    private let rowSpacing: CGFloat = 1
    private let leadIn: CGFloat = 0
    private let returnTime: Date? = nil
    #endif

    private var scale: GuideTimeScale {
        GuideTimeScale(
            start: viewModel.timeline.start, hours: Double(viewModel.timeline.hourCount),
            hourWidth: Theme.hourColumnWidth
        )
    }

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(spacing: rowSpacing, pinnedViews: .sectionHeaders) {
                Section {
                    ForEach(viewModel.channels) { row(for: $0) }
                } header: {
                    #if os(macOS)
                    GuideTimeRuler(scale: scale, scrollOffset: offset + leadingSafeArea)
                    #endif
                }
            }
            // Not left to the rows: the lazy stack may have none yet.
            .frame(width: Theme.channelColumnWidth + scale.width)
            .frame(minHeight: viewport.height, alignment: .top)
            .padding(.top, topInset)
            .locksScrollAxis()
        }
        .scrollPosition($position)
        .refreshable { await onRefresh() }
        .onScrollGeometryChange(for: CGSize.self) { $0.containerSize } action: { _, size in
            viewport = size
            updateRendered()
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
            offset = x
            updateRendered()
        }
        #if os(iOS)
        .modifier(BottomBarHidingModifier())
        .modifier(GuideIslandModifier(leadingSafeArea: $leadingSafeArea))
        #else
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.leading } action: { leadingSafeArea = $0 }
        #endif
        .onAppear(perform: open)
        // The first rows can land after the grid appears (#140).
        .onChange(of: viewModel.channels.count, open)
        .onDisappear {
            scrolling?.cancel()
            hasOpened = false
        }
        .onChange(of: viewModel.selectedDate) {
            updateRendered()
            let time = viewModel.scrollTarget(preferring: returnTime)
            // Unchanged while the half-hour is the same: coming back to the
            // app doesn't undo the user's scrolling.
            if time != target { scroll(to: time) }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active, !keepsPosition, appState.catchupGuideReturnTime == nil {
                viewModel.scrollToNow()
            }
        }
    }

    private func row(for channel: Channel) -> some View {
        ZStack(alignment: .leading) {
            GuideProgramsRow(
                viewModel: viewModel, channel: channel, scale: scale, rendered: rendered, detail: $detail
            )
            .padding(.leading, Theme.channelColumnWidth)
            GuideChannelCell(channel: channel, iconURL: try? client.channelIconURL(channelId: channel.id)) {
                viewModel.playLive(channel, in: appState, using: client)
            }
            .offset(x: offset + leadingSafeArea)
            .zIndex(1)
        }
    }

    // MARK: - Scrolling

    private func updateRendered() {
        guard viewport.width > 0 else { return }
        let leading = offset - Theme.channelColumnWidth
        let hours = scale.hours(from: leading, to: leading + viewport.width)
        if hours != rendered { rendered = hours }
    }

    /// Goes to the current time, once each time the guide appears.
    private func open() {
        guard !hasOpened, !keepsPosition, !viewModel.channels.isEmpty else { return }
        hasOpened = true
        if let returnTime, !Calendar.current.isDate(returnTime, inSameDayAs: viewModel.selectedDate) {
            viewModel.selectedDate = returnTime
        }
        scroll(to: viewModel.scrollTarget(preferring: returnTime))
    }

    /// Puts `time` just past the channel column.
    ///
    /// The scroll view drops a request made before it has rows (#140), and
    /// clamps to those laid out so far: this asks again until it gets there.
    private func scroll(to time: Date?) {
        target = time
        scrolling?.cancel()
        guard let time else { return }
        let returnTime = self.returnTime
        scrolling = Task {
            let x = max(0, scale.offset(of: time) - leadIn)
            for attempt in 0..<8 {
                position.scrollTo(point: CGPoint(x: x, y: 0))
                try? await Task.sleep(for: .milliseconds(attempt == 0 ? 150 : 300))
                if Task.isCancelled { return }
                let furthest = Theme.channelColumnWidth + scale.width - viewport.width
                if abs(offset - min(x, max(0, furthest))) <= 1 { break }
            }
            if let returnTime { appState.clearCatchupGuideReturnTime(ifMatching: returnTime) }
        }
    }
}
#endif
