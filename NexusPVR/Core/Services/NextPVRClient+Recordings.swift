//
//  NextPVRClient+Recordings.swift
//  nextpvr-apple-client
//
//  Recordings and series recordings
//

import Foundation

extension NextPVRClient {
    func getRecordings(filter: String = "ready") async throws -> [Recording] {
        guard !config.isDemoMode else { return [] }
        let response: RecordingListResponse = try await request("recording.list", params: ["filter": filter])
        return response.recordings ?? []
    }

    func getAllRecordings() async throws -> (completed: [Recording], recording: [Recording], scheduled: [Recording]) {
        guard !config.isDemoMode else { return DemoDataProvider.recordings() }
        // In TestFlight/Release cold starts, firing all three at once can race
        // with network path readiness on some devices. Keep this sequence stable.
        let readyResults = try await getRecordings(filter: "ready")
        let inProgressResults = try await getRecordings(filter: "recording")
        let pendingResults = try await getRecordings(filter: "pending")

        // Merge all results, deduplicating by ID
        // Prefer the version from "recording" filter, then "ready", then "pending"
        var recordingsById: [Int: Recording] = [:]
        for recording in pendingResults + readyResults + inProgressResults { recordingsById[recording.id] = recording }

        // Categorize by actual status rather than which filter returned them
        var completed: [Recording] = []
        var active: [Recording] = []
        var scheduled: [Recording] = []
        for recording in recordingsById.values {
            switch recording.recordingStatus {
            case .recording: active.append(recording)
            case .pending, .conflict: scheduled.append(recording)
            default: completed.append(recording)
            }
        }
        return (completed, active, scheduled)
    }

    func scheduleRecording(eventId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleRecording(eventId: eventId); return }
        try await perform("recording.save", params: ["event_id": String(eventId)], action: "schedule recording")
    }

    func scheduleSeriesRecording(eventId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleSeriesRecording(eventId: eventId); return }
        try await perform("recording.recurring.save", params: ["event_id": String(eventId)], action: "schedule series recording")
    }

    func cancelRecording(recordingId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.cancelRecording(recordingId: recordingId); return }
        try await perform("recording.delete", params: ["recording_id": String(recordingId)], action: "cancel recording")
    }

    func getRecurringRecordings() async throws -> [RecurringRecording] {
        guard !config.isDemoMode else { return DemoDataProvider.recurringRecordings() }
        let response: RecurringRecordingListResponse = try await request("recording.recurring.list")
        return response.recurrings ?? []
    }

    func cancelSeriesRecording(recurringId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.cancelSeriesRecording(recurringId: recurringId); return }
        try await perform("recording.recurring.delete", params: ["recurring_id": String(recurringId)], action: "cancel series recording")
    }

    func setRecordingPosition(recordingId: Int, positionSeconds: Int) async throws {
        guard !config.isDemoMode else { return }
        // NextPVR ignores position=0, so use 1 to effectively reset to beginning
        let position = max(positionSeconds, 1)
        let _: APIResponse = try await request("recording.watched.set", params: [
            "recording_id": String(recordingId),
            "position": String(position)
        ])
    }

    func recordingStreamURL(recordingId: Int) async throws -> URL {
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }
        let sid = try await refreshSessionForStreaming()
        guard let url = connection.url("/live?recording=\(recordingId)&sid=\(sid)") else {
            throw PVRClientError.invalidResponse
        }
        return url
    }

    func recordingArtworkURL(recordingId: Int, fanart: Bool) -> URL? {
        guard !config.isDemoMode else { return DemoDataProvider.recordingArtworkURL(recordingId: recordingId, fanart: fanart) }
        return connection.url("/services/service", query: [
            ("method", "recording.artwork"), ("recording_id", String(recordingId)), ("with_placeholder", "true")
        ] + (fanart ? [("fanart", "true")] : []))
    }
}
