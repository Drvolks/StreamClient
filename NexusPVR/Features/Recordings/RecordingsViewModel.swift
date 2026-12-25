//
//  RecordingsViewModel.swift
//  nextpvr-apple-client
//
//  View model for recordings list
//

import Combine
import Foundation

@MainActor
final class RecordingsViewModel: ObservableObject, ActionRunner {
    @Published var completedRecordings: [Recording] = []
    @Published var activeRecordings: [Recording] = []
    @Published var scheduledRecordings: [Recording] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var filter: RecordingsFilter = .completed
    @Published var durationMismatches: [Int: (expected: Int, detected: Int)] = [:]
    @Published var durationUnverifiable: Set<Int> = []

    // What the page presents — see RecordingsViewModel+Actions.swift
    /// The recording whose details are shown.
    @Published var selectedRecording: Recording?
    /// Being recorded: waiting for "from the beginning" or "live".
    @Published var inProgressRecording: Recording?
    /// Part-watched: waiting for "resume" or "from the beginning".
    @Published var resumeRecording: Recording?
    /// Waiting for the user to confirm its deletion.
    @Published var pendingDelete: Recording?
    @Published var actionError: String?
    @Published var isCancellingSeries = false
    var recurringRecordings: [RecurringRecording] = []

    let client: PVRClient
    /// Whether to read the recordings' files to check their duration
    /// (Settings › Recordings, off by default).
    let verifiesDurations: () -> Bool
    /// The running duration check; replaced (and cancelled) on every load.
    var probeTask: Task<Void, Never>?

    init(
        client: PVRClient,
        verifiesDurations: @escaping () -> Bool = { UserPreferences.load().verifyRecordingDurations }
    ) {
        self.client = client
        self.verifiesDurations = verifiesDurations
    }

    // MARK: - Lists

    var hasActiveRecordings: Bool { !activeRecordings.isEmpty }

    /// Recordings shown in the main list: the next one first when scheduled,
    /// the latest one first otherwise.
    var filteredRecordings: [Recording] {
        switch filter {
        case .completed: completedRecordings.sortedByStart(.orderedDescending)
        case .recording: activeRecordings.sortedByStart(.orderedDescending)
        case .scheduled: scheduledRecordings.sortedByStart(.orderedAscending)
        }
    }

    /// Every recorded, recording or scheduled series, by name.
    var recordingsSeriesSummaries: [RecordingsSeriesSummary] {
        let active = activeRecordings.groupedBySeries()
        let completed = completedRecordings.groupedBySeries()
        let scheduled = scheduledRecordings.groupedBySeries()
        return Set(active.keys).union(completed.keys).union(scheduled.keys)
            .map { name in
                RecordingsSeriesSummary(
                    name: name,
                    active: (active[name] ?? []).sortedByStart(.orderedDescending),
                    completed: (completed[name] ?? []).sortedByStart(.orderedDescending),
                    scheduled: (scheduled[name] ?? []).sortedByStart(.orderedAscending)
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func seriesSummary(named seriesName: String) -> RecordingsSeriesSummary? {
        recordingsSeriesSummaries.first { $0.name == seriesName }
    }

    // MARK: - Server

    func loadRecordings() async {
        guard client.isConfigured else { return }

        isLoading = true
        error = nil
        defer { isLoading = false }

        do {
            if !client.isAuthenticated {
                try await client.authenticate()
            }

            (completedRecordings, activeRecordings, scheduledRecordings) = try await client.getAllRecordings()
            probeDurations()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func deleteRecording(_ recording: Recording) async throws {
        try await client.cancelRecording(recordingId: recording.id)
        completedRecordings.removeAll { $0.id == recording.id }
        activeRecordings.removeAll { $0.id == recording.id }
        scheduledRecordings.removeAll { $0.id == recording.id }
    }

    /// Shows a recording as unplayed right away, before the server confirms.
    func resetPlaybackPosition(for recordingId: Int) {
        for list in [\RecordingsViewModel.completedRecordings, \.activeRecordings] {
            if let index = self[keyPath: list].firstIndex(where: { $0.id == recordingId }) {
                self[keyPath: list][index].playbackPosition = 0
            }
        }
    }
}
