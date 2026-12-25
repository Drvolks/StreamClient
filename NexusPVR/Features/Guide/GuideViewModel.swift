//
//  GuideViewModel.swift
//  nextpvr-apple-client
//
//  The guide's day, filters, listings and recordings
//

import SwiftUI
import Combine

@MainActor
final class GuideViewModel: ObservableObject, ActionRunner {
    @Published var recordings: [Recording] = [] {
        didSet { recordingIndex = RecordingIndex(recordings) }
    }
    @Published private(set) var hasLoaded = false
    @Published private(set) var error: String?
    @Published var actionError: String?

    @Published var selectedDate = Date()

    /// Whether the date navigator can go earlier than today. Off by
    /// default — NextPVR has no server-side program archive, so browsing
    /// history there would only ever show dead air. Dispatcharr's catch-up
    /// feature (#119) is the reason to allow it.
    #if DISPATCHERPVR
    var allowsPastDates = true
    #else
    var allowsPastDates = false
    #endif

    @Published var channelSearchText = ""
    @Published var selectedProfileId: Int?
    @Published var selectedGroupId: Int?
    @Published var showFilters = false

    /// Set by `loadData`.
    weak var epgCache: EPGCache?

    private var recordingIndex = RecordingIndex()
    private var cachedTimeline: GuideTimeline?
    /// The selected day's programs per channel (#141): working them out scans
    /// the channel's whole multi-day listing.
    private var dayPrograms: [Int: [Program]] = [:]
    private var dayProgramsKey: (day: Date, generation: Int)?

    // MARK: - Loading

    func loadData(using client: PVRClient, epgCache: EPGCache) async {
        self.epgCache = epgCache
        guard client.isConfigured else { return }
        error = nil

        // The app loads the channels as it starts.
        while !epgCache.hasLoaded, epgCache.error == nil {
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return }
        }
        error = epgCache.error
        if error == nil {
            do {
                recordings = try await client.everyRecording()
            } catch {
                self.error = error.localizedDescription
            }
        }
        hasLoaded = true
    }

    /// Re-fetches channels, guide and recordings, so channels added on the
    /// server appear. The grid keeps showing the current data meanwhile.
    func refresh(using client: PVRClient) async {
        guard let epgCache, client.isConfigured else { return }
        await epgCache.refresh(using: client, profileId: selectedProfileId)
        error = epgCache.error
        await reloadRecordings(using: client)
    }

    /// The indicators stay as they were when it fails.
    func reloadRecordings(using client: PVRClient) async {
        if let recordings = try? await client.everyRecording() { self.recordings = recordings }
    }

    // MARK: - Channels

    var hasActiveFilters: Bool {
        selectedProfileId != nil || selectedGroupId != nil
    }

    func channelFilter(_ kind: ChannelFilterKind) -> Int? {
        switch kind {
        case .group: selectedGroupId
        case .profile: selectedProfileId
        }
    }

    func selectChannelFilter(_ kind: ChannelFilterKind, _ value: Int?) {
        switch kind {
        case .group: selectedGroupId = value
        case .profile: selectedProfileId = value
        }
    }

    /// The group is ignored while a profile is selected.
    var channels: [Channel] {
        epgCache?.channels(profile: selectedProfileId, group: selectedGroupId, matching: channelSearchText) ?? []
    }

    // MARK: - Programs

    func programs(for channel: Channel) -> [Program] {
        epgCache?.epg[channel.id] ?? []
    }

    /// The selected day's programs that end after the timeline starts.
    func visiblePrograms(for channel: Channel) -> [Program] {
        guard let epgCache else { return [] }
        let key = (day: timeline.day.lowerBound, generation: epgCache.epgGeneration)
        if dayProgramsKey.map({ $0 != key }) ?? true {
            dayPrograms = [:]
            dayProgramsKey = key
        }
        let programs = dayPrograms[channel.id] ?? epgCache.programs(for: channel.id, on: selectedDate)
        dayPrograms[channel.id] = programs
        return isOnToday ? programs.filter { $0.endDate > timeline.start } : programs
    }

    func recording(of program: Program) -> Recording? {
        recordingIndex[program]
    }

    /// Falls back to a recording in progress on the same channel meanwhile.
    func recordingId(for program: Program, channelId: Int? = nil) -> Int? {
        if let recording = recording(of: program) { return recording.id }
        guard let channelId = channelId ?? program.channelId else { return nil }
        return recordings.first {
            guard $0.channelId == channelId, $0.recordingStatus == .recording,
                  let start = $0.startDate, let end = $0.endDate else { return false }
            return start < program.endDate && end > program.startDate
        }?.id
    }

    func detail(of program: Program, on channel: Channel) -> ProgramDetail {
        ProgramDetail(
            program: program, channel: channel,
            recordingId: recordingId(for: program), guideReturnTime: program.startDate
        )
    }

    // MARK: - Day

    var timeline: GuideTimeline {
        if let cachedTimeline, cachedTimeline.isCurrent(for: selectedDate, includesPastHours: allowsPastDates) {
            return cachedTimeline
        }
        let timeline = GuideTimeline(day: selectedDate, includesPastHours: allowsPastDates)
        cachedTimeline = timeline
        return timeline
    }

    /// Where the grid scrolls to: `preferred` when it is on the selected day,
    /// else now, or midnight on another day. Nil for a timeline that already
    /// starts now.
    func scrollTarget(preferring preferred: Date? = nil) -> Date? {
        if let preferred, Calendar.current.isDate(preferred, inSameDayAs: selectedDate) {
            return preferred.halfHourStart
        }
        guard isOnToday else { return timeline.start }
        return allowsPastDates ? Date().halfHourStart : nil
    }

    var isOnToday: Bool {
        Calendar.current.isDateInToday(selectedDate)
    }

    /// Earliest day the guide can display. Dispatcharr may browse history,
    /// but never before the oldest program actually present in EPGCache.
    /// A nil cache preserves the standalone ViewModel behavior used by tests.
    private var minimumNavigableDate: Date? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard allowsPastDates else { return today }
        guard let epgCache else { return nil }
        guard let earliestEPGDate = epgCache.earliestEPGDate else { return today }
        return min(today, calendar.startOfDay(for: earliestEPGDate))
    }

    /// Whether the previous-day control would remain inside the cached EPG.
    var canGoToPreviousDay: Bool {
        guard let minimumNavigableDate else { return true }
        return Calendar.current.startOfDay(for: selectedDate) > minimumNavigableDate
    }

    func scrollToNow() {
        selectedDate = Date()
    }

    func previousDay() {
        guard canGoToPreviousDay else { return }
        moveDay(by: -1)
        clampSelectedDateToAvailableEPG()
    }

    func nextDay() {
        moveDay(by: 1)
    }

    private func moveDay(by days: Int) {
        selectedDate = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) ?? selectedDate
    }

    func clampSelectedDateToAvailableEPG() {
        guard let minimumNavigableDate,
              Calendar.current.startOfDay(for: selectedDate) < minimumNavigableDate else { return }
        selectedDate = minimumNavigableDate
    }

    /// Changes the day, then fetches its programs and its neighbours'.
    func navigate(using client: PVRClient, _ move: () -> Void) {
        move()
        Task {
            guard let epgCache else { return }
            await epgCache.ensureDay(selectedDate, using: client)
            await epgCache.prefetchAdjacentDays(around: selectedDate, using: client)
        }
    }

    // MARK: - Actions

    func playLive(_ channel: Channel, in appState: AppState, using client: PVRClient) {
        perform { _ in try await appState.playLive(channel, using: client) }
    }

    func playFromStart(_ program: Program, recordingId: Int, in appState: AppState, using client: PVRClient) {
        perform { _ in
            try await appState.playFromStart(recordingId: recordingId, title: program.name, using: client)
        }
    }

    func record(_ program: Program, on channel: Channel, using client: PVRClient) {
        Task {
            try? await client.scheduleRecording(program: program, channel: channel)
            await reloadRecordings(using: client)
        }
    }

    func cancelRecording(_ id: Int, using client: PVRClient) {
        Task {
            try? await client.cancelRecording(recordingId: id)
            await reloadRecordings(using: client)
        }
    }
}
