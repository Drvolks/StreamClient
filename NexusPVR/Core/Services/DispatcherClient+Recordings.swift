//
//  DispatcherClient+Recordings.swift
//  DispatcherPVR
//
//  Recordings: list, schedule, cancel, play
//

import Foundation

extension DispatcherClient {
    func getAllRecordings() async throws -> (completed: [Recording], recording: [Recording], scheduled: [Recording]) {
        guard !config.isDemoMode else { return DemoDataProvider.recordings() }
        if useOutputEndpoints { return ([], [], []) }

        let items: [DispatcharrRecording] = try await fetchAllPages(connection.url("/api/channels/recordings/"))
        recordingIdToPlaybackPath = Dictionary(uniqueKeysWithValues: items.compactMap { item in
            item.customProperties?.fileURL?.nonBlank.map { (item.id, $0) }
        })
        let positions = RecordingPositionStore.load()
        let recordings = items.map { $0.toRecording(positions: positions) }
        var completed: [Recording] = []
        var active: [Recording] = []
        var scheduled: [Recording] = []

        let now = Date()
        for recording in recordings {
            if let endDate = recording.endDate, endDate < now {
                completed.append(recording)
            } else if let startDate = recording.startDate, startDate <= now,
                      let endDate = recording.endDate, endDate > now {
                active.append(recording)
            } else {
                scheduled.append(recording)
            }
        }

        return (completed, active, scheduled)
    }

    func scheduleRecording(eventId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleRecording(eventId: eventId); return }
        try await createRecording(of: try await fetchProgramDetails(eventId: eventId), fallbackChannelId: nil)
    }

    func scheduleRecording(program: Program, channel: Channel?) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleRecording(eventId: program.id); return }
        let fallbackChannelId = channel?.id ?? program.channelId

        do {
            try await createRecording(of: try await fetchProgramDetails(eventId: program.id), fallbackChannelId: fallbackChannelId)
        } catch {
            guard shouldFallbackToProgramContext(error), let fallbackChannelId else { throw error }
            try await createRecording(channelId: fallbackChannelId, program: DispatcharrProgramRef(
                id: nil,
                startTime: Self.iso8601String(fromUnix: program.start),
                endTime: Self.iso8601String(fromUnix: program.end),
                title: program.name,
                subTitle: program.subtitle,
                description: program.desc,
                tvgId: nil,
                bannerURL: program.bannerURL
            ))
        }
    }

    func cancelRecording(recordingId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.cancelRecording(recordingId: recordingId); return }
        try await authenticatedDelete(connection.url("/api/channels/recordings/\(recordingId)/"))
    }

    func setRecordingPosition(recordingId: Int, positionSeconds: Int) async throws {
        guard !config.isDemoMode else { return }
        // Dispatcharr doesn't track playback positions, so they live in a
        // store synced between this user's devices through iCloud (#183),
        // and through the server's app data where it has it (#199).
        var positions = RecordingPositionStore.load()
        positions.set(recordingId: recordingId, position: positionSeconds)
        positions.save()
    }

    func fetchProgramDetails(eventId: Int) async throws -> DispatcharrProgram {
        try await authenticatedRequest(connection.url("/api/epg/programs/\(eventId)/"))
    }

    private func createRecording(of program: DispatcharrProgram, fallbackChannelId: Int?) async throws {
        guard let channelId = program.channel
                ?? program.tvgId.flatMap({ channelIndex.channelIdsByTvgId[$0]?.first })
                ?? fallbackChannelId else {
            throw PVRClientError.apiError("Cannot determine channel for this program")
        }
        try await createRecording(channelId: channelId, program: DispatcharrProgramRef(
            id: program.idWasSynthetic ? nil : program.id,
            startTime: program.startTime,
            endTime: program.endTime,
            title: program.title,
            subTitle: program.subTitle,
            description: program.description,
            tvgId: program.tvgId,
            bannerURL: program.bannerURL
        ))
    }

    private func createRecording(channelId: Int, program: DispatcharrProgramRef) async throws {
        let body = try JSONEncoder().encode(DispatcharrRecordingRequest(
            startTime: program.startTime ?? "",
            endTime: program.endTime ?? "",
            channel: channelId,
            customProperties: DispatcharrCustomProperties(program: program)
        ))
        try await authenticatedRequestData(connection.url("/api/channels/recordings/"), method: "POST", body: body)
    }

    private func shouldFallbackToProgramContext(_ error: Error) -> Bool {
        if case let PVRClientError.apiError(message) = error {
            let lowercased = message.lowercased()
            return lowercased.contains("no programdata matches") ||
                lowercased.contains("cannot determine channel")
        }
        if case PVRClientError.invalidResponse = error {
            return true
        }
        return false
    }

    private nonisolated static func iso8601String(fromUnix timestamp: Int) -> String {
        Date(timeIntervalSince1970: TimeInterval(timestamp)).formatted(.iso8601WithFractionalSeconds)
    }

    // MARK: - Playback

    func recordingStreamURL(recordingId: Int) async throws -> URL {
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }
        if !isAuthenticated {
            try await authenticate()
        }
        if let cachedURL = recordingIdToPlaybackPath[recordingId].flatMap(absoluteURL) {
            return cachedURL
        }
        let details: DispatcharrRecording? = try? await authenticatedRequest(connection.url("/api/channels/recordings/\(recordingId)/"))
        if let path = details?.customProperties?.fileURL?.nonBlank, let resolved = absoluteURL(from: path) {
            recordingIdToPlaybackPath[recordingId] = path
            return resolved
        }
        guard let url = connection.url("/api/channels/recordings/\(recordingId)/file/") else {
            throw PVRClientError.invalidResponse
        }
        return url
    }

    func recordingArtworkURL(recordingId: Int, fanart: Bool) -> URL? {
        guard !config.isDemoMode else { return DemoDataProvider.recordingArtworkURL(recordingId: recordingId, fanart: fanart) }
        return nil
    }
}
