//
//  CalendarView.swift
//  PVR Client
//
//  The programs that match the topics or are going to be recorded, on a day or
//  a week
//

import SwiftUI

#if !os(tvOS)
struct CalendarView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @StateObject private var viewModel = TopicsViewModel()
    @Environment(\.colorScheme) private var colorScheme
    @State private var mode: CalendarMode = .day
    @State private var keyword = ""
    @State private var detail: ProgramDetail?

    /// The date and the scheduled filter are kept in `AppState`, so they survive
    /// macOS swapping the calendar out for the player.
    private var span: CalendarSpan {
        CalendarSpan(mode: mode, date: appState.calendarSelectedDate)
    }

    private var programsByDay: [Date: [MatchingProgram]] {
        let filter = CalendarProgramFilter(keyword: keyword, scheduledOnly: appState.calendarShowsScheduledOnly)
        let programs = filter.apply(to: viewModel.matchingPrograms, scheduledProgramIds: viewModel.scheduledProgramIds)
        return Dictionary(grouping: programs) { Calendar.current.startOfDay(for: $0.program.startDate) }
    }

    private var controls: CalendarControls {
        CalendarControls(
            span: span,
            canGoBack: span.canGoBack(to: epgCache.earliestArchiveDay),
            keywords: Set(viewModel.matchingPrograms.map(\.matchedKeyword)).sorted(),
            mode: $mode, keyword: $keyword, scheduledOnly: $appState.calendarShowsScheduledOnly
        ) { offset in
            appState.calendarSelectedDate = span.date(movedBy: offset, notBefore: epgCache.earliestArchiveDay)
        }
    }

    var body: some View {
        PageStack {
            VStack(spacing: 0) {
                #if os(macOS)
                MacCalendarHeader(controls: controls) { appState.calendarSelectedDate = Date() }
                #endif
                if mode == .week { CalendarWeekHeader(days: span.days) }
                CalendarTimeline(
                    span: span, programs: programsByDay, scheduledProgramIds: viewModel.scheduledProgramIds
                ) { item in
                    detail = ProgramDetail(program: item.program, channel: item.channel)
                }
            }
            .accessibilityIdentifier("calendar-view")
            .background(MidnightGradients.ground(colorScheme))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(MidnightPalette.railHead, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sidebarMenuToolbar()
            .toolbar { CalendarToolbar(controls: controls) }
            #endif
            .programDetails($detail) {
                Task { await load() }
            }
        }
        .task(id: "\(epgCache.hasLoaded) \(epgCache.archiveDays) \(String(describing: epgCache.earliestEPGDate))") {
            await load()
            await loadArchive()
        }
    }

    private func load() async {
        await viewModel.load(using: client, cache: epgCache, includesCatchup: true)
    }

    /// Waiting for the oldest day also joins any full load already running, so
    /// past days don't briefly appear empty.
    private func loadArchive() async {
        guard epgCache.archiveDays > 0 else { return }
        await epgCache.ensureDays(from: epgCache.earliestArchiveDay, through: Date(), using: client)
        guard !Task.isCancelled else { return }
        appState.calendarSelectedDate = max(appState.calendarSelectedDate, epgCache.earliestArchiveDay)
        await load()
    }
}
#endif
