//
//  ProgramDetailViewModel.swift
//  PVR Client
//
//  What is recorded, or going to be, of the program whose details are shown, and
//  the actions that change it
//

import Combine
import Foundation

@MainActor
final class ProgramDetailViewModel: ObservableObject {
    let detail: ProgramDetail
    @Published private(set) var isScheduled: Bool
    @Published private(set) var isSeriesScheduled = false
    @Published private(set) var recordingInProgress: Recording?
    @Published private(set) var completedRecording: Recording?

    private var recordingId: Int?
    private var seriesRuleId: Int?
    private let onRecordingChanged: (() -> Void)?

    private var program: Program { detail.program }

    init(_ detail: ProgramDetail, onRecordingChanged: (() -> Void)? = nil) {
        self.detail = detail
        self.onRecordingChanged = onRecordingChanged
        isScheduled = detail.recordingId != nil
        recordingId = detail.recordingId
        completedRecording = detail.completedRecording
    }

    /// Nothing changes when the server can't be asked.
    func load(using client: some PVRClientProtocol) async {
        guard let recordings = try? await client.everyRecording() else { return }
        let recording = RecordingIndex(recordings.filter(\.recordingStatus.isActiveOrScheduled))[program]
        isScheduled = recording != nil
        recordingId = recording?.id
        recordingInProgress = recording?.recordingStatus == .recording ? recording : nil
        #if DISPATCHERPVR
        isSeriesScheduled = recording != nil && program.seriesInfo != nil
        #else
        seriesRuleId = recording?.seriesRuleId
        if seriesRuleId == nil, program.seriesInfo != nil {
            seriesRuleId = try? await client.getRecurringRecordings()
                .first { $0.enabled ?? true && Self.isSame($0.name, program.name) }?.id
        }
        isSeriesScheduled = seriesRuleId != nil
        #endif

        let earlierAiring = recordings.first {
            $0.recordingStatus == .ready && Self.isSame($0.name, program.name)
                && ($0.channelId == nil || $0.channelId == detail.channel.id)
        }
        completedRecording = earlierAiring ?? completedRecording
    }

    func record(using client: some PVRClientProtocol) async throws {
        try await client.scheduleRecording(program: program, channel: detail.channel)
        await recorded(using: client)
    }

    #if DISPATCHERPVR
    /// `mode` is "new" for new episodes only, or "all".
    func recordSeries(mode: String, using client: PVRClient) async throws {
        try await client.scheduleSeriesRecording(eventId: program.id, mode: mode)
        await recorded(using: client)
    }
    #else
    func recordSeries(using client: some PVRClientProtocol) async throws {
        try await client.scheduleSeriesRecording(eventId: program.id)
        await recorded(using: client)
    }
    #endif

    func cancelRecording(using client: some PVRClientProtocol) async throws {
        if recordingId == nil { await load(using: client) }
        guard let recordingId else { return }
        try await client.cancelRecording(recordingId: recordingId)
        isScheduled = false
        self.recordingId = nil
        notify()
    }

    func cancelSeries(using client: some PVRClientProtocol) async throws {
        #if DISPATCHERPVR
        var id = recordingId
        if id == nil { id = await upcomingEpisodeRecordingId(using: client) }
        if let id { try await client.cancelRecording(recordingId: id) }
        #else
        if let id = seriesRuleId ?? recordingId { try await client.cancelSeriesRecording(recurringId: id) }
        #endif
        isSeriesScheduled = false
        seriesRuleId = nil
        await load(using: client)
        notify()
    }

    #if DISPATCHERPVR
    private func upcomingEpisodeRecordingId(using client: some PVRClientProtocol) async -> Int? {
        let series = program.seriesInfo?.seriesName ?? program.name
        guard let (_, _, scheduled) = try? await client.getAllRecordings() else { return nil }
        return scheduled.first { Self.isSame($0.seriesInfo?.seriesName ?? $0.name, series) }?.id
    }
    #endif

    private func recorded(using client: some PVRClientProtocol) async {
        isScheduled = true
        await load(using: client)
        notify()
    }

    private func notify() {
        NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
        onRecordingChanged?()
    }

    private static func isSame(_ name: String, _ other: String) -> Bool {
        func key(_ name: String) -> String {
            name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return key(name) == key(other)
    }
}
