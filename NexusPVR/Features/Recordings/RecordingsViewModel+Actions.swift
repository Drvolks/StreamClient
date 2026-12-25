//
//  RecordingsViewModel+Actions.swift
//  PVR Client
//
//  What the buttons and menus of the Recordings page do
//

import Foundation

extension RecordingsViewModel {
    /// Selecting a row plays the recording, or asks how to when there is a
    /// choice. One that can't be played shows its details.
    func select(_ recording: Recording, in appState: AppState) {
        if recording.recordingStatus == .recording {
            inProgressRecording = recording
        } else if !recording.recordingStatus.isPlayable {
            selectedRecording = recording
        } else if recording.isResumable {
            resumeRecording = recording
        } else {
            play(recording, in: appState)
        }
    }

    /// Resumes a part-watched recording, starts any other from the beginning.
    func resumeOrRestart(_ recording: Recording, in appState: AppState) {
        if recording.isResumable {
            play(recording, in: appState)
        } else {
            playFromBeginning(recording, in: appState)
        }
    }

    func play(_ recording: Recording, in appState: AppState) {
        guard !recording.isWatched else { return playFromBeginning(recording, in: appState) }
        perform { try await appState.play(recording, using: $0.client) }
    }

    func playFromBeginning(_ recording: Recording, in appState: AppState) {
        resetPlaybackPosition(for: recording.id)
        perform { try await appState.play(recording, fromBeginning: true, using: $0.client) }
    }

    func playLive(_ recording: Recording, in appState: AppState) {
        perform { try await appState.playLive(recording, using: $0.client) }
    }

    func delete(_ recording: Recording) {
        perform { try await $0.deleteRecording(recording) }
    }

    /// The rule that records a series, if it can be cancelled. On NextPVR the
    /// list of rules has it even when the guide holds no future episode.
    func recurringId(ofSeries name: String) -> Int? {
        recurringRecordings.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.id
            ?? seriesSummary(named: name)?.recurringId
    }

    func cancelSeries(recurringId: Int) {
        guard !isCancellingSeries else { return }
        isCancellingSeries = true
        perform {
            defer { $0.isCancellingSeries = false }
            #if DISPATCHERPVR
            try await $0.client.cancelRecording(recordingId: recurringId)
            #else
            try await $0.client.cancelSeriesRecording(recurringId: recurringId)
            #endif
            NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
            await $0.reload()
        }
    }

    func reload() async {
        await loadRecordings()
        if let recurring = try? await client.getRecurringRecordings() {
            recurringRecordings = recurring
        }
    }

    /// The series' poster or fanart, from any of its recordings.
    func artworkURL(for summary: RecordingsSeriesSummary, fanart: Bool = false) -> URL? {
        summary.all.first.flatMap { client.recordingArtworkURL(recordingId: $0.id, fanart: fanart) }
            ?? summary.bannerURL.flatMap(URL.init(string:))
    }

    /// A duration problem found while checking the stream, if any.
    func durationWarning(for recording: Recording) -> String? {
        if let (expected, detected) = durationMismatches[recording.id] {
            // Big enough for its length: the stream's own duration is wrong.
            let seemsComplete = recording.size.map { Double($0) / Double(expected) >= 200_000 } ?? false
            return seemsComplete
                ? "Detected stream duration \(formatDuration(detected)), playback may be impacted"
                : "Duration mismatch: expected \(formatDuration(expected)), detected \(formatDuration(detected))"
        }
        return durationUnverifiable.contains(recording.id)
            ? "Duration could not be verified for this stream, playback may be impacted"
            : nil
    }
}
