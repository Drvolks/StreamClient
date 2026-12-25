//
//  FakePVRClient.swift
//  PVR ClientTests
//
//  A server with the recordings a test gives it, and what it was asked to change
//

import Combine
import Foundation
@testable import NextPVR

@MainActor
final class FakePVRClient: PVRClientProtocol {
    var recordings: [Recording] = []
    var rules: [RecurringRecording] = []
    /// Every request fails while set.
    var error: PVRClientError?
    private(set) var requests: [String] = []

    var isAuthenticated = true
    let isConnecting = false
    let isConfigured = true
    private(set) var config = ServerConfig(host: "fake")
    var hasActiveLiveStream = false
    /// What the next sign-ins throw, in order; the ones after that succeed.
    var signInErrors: [Error] = []
    private(set) var signIns = 0
    /// What every recording and catch-up session streams.
    var streamURL: URL?
    /// Runs before a stream address is given out.
    var onStreamRequest: (() async -> Void)?

    private func log(_ request: String) throws {
        if let error { throw error }
        requests.append(request)
    }

    func getAllRecordings() async throws -> (completed: [Recording], recording: [Recording], scheduled: [Recording]) {
        if let error { throw error }
        return (
            recordings.filter { !$0.recordingStatus.isActiveOrScheduled },
            recordings.filter { $0.recordingStatus == .recording },
            recordings.filter(\.recordingStatus.isScheduled)
        )
    }

    func getRecurringRecordings() async throws -> [RecurringRecording] { rules }
    func scheduleRecording(eventId: Int) async throws { try log("record \(eventId)") }
    func scheduleSeriesRecording(eventId: Int) async throws { try log("record series \(eventId)") }

    func cancelRecording(recordingId: Int) async throws {
        try log("cancel \(recordingId)")
        recordings.removeAll { $0.id == recordingId }
    }

    func cancelSeriesRecording(recurringId: Int) async throws {
        try log("cancel series \(recurringId)")
        rules.removeAll { $0.id == recurringId }
        recordings.removeAll { $0.recurringParent == recurringId }
    }

    func authenticate() async throws {
        signIns += 1
        if !signInErrors.isEmpty { throw signInErrors.removeFirst() }
        isAuthenticated = true
    }

    func resumeSession() async throws { try await authenticate() }
    func disconnect() {}
    func updateConfig(_ newConfig: ServerConfig) { config = newConfig }
    func updateCustomHost(_ host: String, mode: CustomHostMode, wiFiSSID: String?) {}
    func getChannels() async throws -> [Channel] { [] }
    func getListings(channelId: Int) async throws -> [Program] { [] }
    func getAllListings(for channels: [Channel]) async throws -> [Int: [Program]] { [:] }
    func setRecordingPosition(recordingId: Int, positionSeconds: Int) async throws {}
    func liveStreamURL(channelId: Int) async throws -> URL { throw PVRClientError.invalidResponse }
    func recordingStreamURL(recordingId: Int) async throws -> URL { try await stream("stream \(recordingId)") }
    func channelUUID(forChannelId id: Int) -> String? { id > 0 ? "uuid-\(id)" : nil }

    func startCatchupSession(channelUuid: String, start: Date) async throws -> (url: URL, id: String) {
        (try await stream("catch-up \(channelUuid) \(start.ISO8601Format())"), "session")
    }

    func endCatchupSession(_ sessionId: String) async { try? log("end \(sessionId)") }

    private func stream(_ request: String) async throws -> URL {
        await onStreamRequest?()
        try log(request)
        guard let streamURL else { throw PVRClientError.invalidResponse }
        return streamURL
    }

    func streamAuthHeaders() -> [String: String] { [:] }
    func channelIconURL(channelId: Int) throws -> URL? { nil }
    func recordingArtworkURL(recordingId: Int, fanart: Bool) -> URL? { nil }
}
