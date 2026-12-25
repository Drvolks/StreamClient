//
//  PVRClientProtocol.swift
//  PVR Client
//
//  Shared protocol for PVR API clients
//

import Foundation

@MainActor
protocol PVRClientProtocol: ObservableObject {
    var isAuthenticated: Bool { get }
    var isConnecting: Bool { get }
    var isConfigured: Bool { get }
    var config: ServerConfig { get }

    func authenticate() async throws
    /// Called when the app returns to the foreground: make sure the session
    /// is usable, signing in again only when it has to.
    func resumeSession() async throws
    func disconnect()
    func updateConfig(_ newConfig: ServerConfig)
    /// Changes only the custom host settings, keeping the session (#165).
    func updateCustomHost(_ host: String, mode: CustomHostMode, wiFiSSID: String?)
    func getChannels() async throws -> [Channel]
    func getListings(channelId: Int) async throws -> [Program]
    func getAllListings(for channels: [Channel]) async throws -> [Int: [Program]]
    /// Fast first-paint EPG fetch — should return programs covering today (and ideally tomorrow).
    /// Default falls back to getAllListings; clients with a dedicated endpoint should override.
    /// `profileId` is the channel profile the channels were loaded for, if any.
    func getFastListings(for channels: [Channel], profileId: Int?) async throws -> [Int: [Program]]
    /// Listings overlapping `window` only, so a single day can be loaded
    /// without downloading the whole EPG. Returns nil when the backend can
    /// only serve the full EPG; callers then use `getAllListings`.
    func getListings(for channels: [Channel], in window: DateInterval, profileId: Int?) async throws -> [Int: [Program]]?
    func getAllRecordings() async throws -> (completed: [Recording], recording: [Recording], scheduled: [Recording])
    func scheduleRecording(eventId: Int) async throws
    func scheduleRecording(program: Program, channel: Channel?) async throws
    func scheduleSeriesRecording(eventId: Int) async throws
    func cancelRecording(recordingId: Int) async throws
    func cancelSeriesRecording(recurringId: Int) async throws
    func getRecurringRecordings() async throws -> [RecurringRecording]
    func setRecordingPosition(recordingId: Int, positionSeconds: Int) async throws
    func liveStreamURL(channelId: Int) async throws -> URL
    /// Renew the server-side live stream handle so the backend doesn't reclaim the
    /// tuner while the client isn't reading (e.g. while paused). Returns the current
    /// timeshift buffer state when the backend reports it.
    /// Default is a no-op for backends that don't require renewals.
    func renewLiveStream() async throws -> LiveStreamInfo?
    /// Release the server-side resources of the live stream opened at `url`
    /// (what `liveStreamURL` returned). Does nothing once another stream has been
    /// opened: that already released this one, and a player that closes after
    /// the next one started must not take its stream away.
    /// Best-effort; must not throw.
    func stopLiveStream(openedAt url: URL) async
    /// True while a server-side live stream handle is open. Callers that
    /// re-authenticate opportunistically must skip it while this holds: a new
    /// session orphans the handle that `/live` was opened under.
    var hasActiveLiveStream: Bool { get }
    /// URL replaying the live buffer from `byteOffset`, or nil when the backend
    /// has no seekable server-side buffer.
    func liveStreamSeekURL(byteOffset: Int64) -> URL?
    /// Set when the last `liveStreamURL(channelId:)` could not honour the user's
    /// chosen stream quality and fell back to the original stream. The player
    /// shows this once so the fallback isn't silent; nil when nothing to report.
    var streamQualityNotice: String? { get }
    /// Clears the notice once the player has shown it.
    func clearStreamQualityNotice()
    func recordingStreamURL(recordingId: Int) async throws -> URL
    func streamAuthHeaders() -> [String: String]
    func channelIconURL(channelId: Int) throws -> URL?
    func recordingArtworkURL(recordingId: Int, fanart: Bool) -> URL?

    // Catch-up (#119), which only Dispatcharr has.

    /// What the catch-up API calls the channel; nil until the channels are
    /// loaded, or when the server has no catch-up.
    func channelUUID(forChannelId id: Int) -> String?
    /// Opens a session on the archive of a channel, from the program that aired
    /// at `start`. `url` has to be read within 60 seconds, and the session ends
    /// after 10 minutes without a read.
    func startCatchupSession(channelUuid: String, start: Date) async throws -> (url: URL, id: String)
    /// Frees the session's place on the server. Best-effort: it would expire anyway.
    func endCatchupSession(_ sessionId: String) async
}

extension PVRClientProtocol {
    func scheduleRecording(program: Program, channel: Channel?) async throws {
        _ = channel
        try await scheduleRecording(eventId: program.id)
    }

    func getFastListings(for channels: [Channel], profileId: Int?) async throws -> [Int: [Program]] {
        try await getAllListings(for: channels)
    }

    func getListings(for channels: [Channel], in window: DateInterval, profileId: Int?) async throws -> [Int: [Program]]? {
        nil
    }

    func renewLiveStream() async throws -> LiveStreamInfo? { nil }

    func stopLiveStream(openedAt url: URL) async {}

    var hasActiveLiveStream: Bool { false }

    func liveStreamSeekURL(byteOffset: Int64) -> URL? { nil }

    var streamQualityNotice: String? { nil }

    func clearStreamQualityNotice() {}

    func channelUUID(forChannelId id: Int) -> String? { nil }

    func startCatchupSession(channelUuid: String, start: Date) async throws -> (url: URL, id: String) {
        throw PVRClientError.catchupUnavailable
    }

    func endCatchupSession(_ sessionId: String) async {}
}
