//
//  RecordingFetcher.swift
//  PVR Client
//
//  Recent recordings for the Top Shelf extension.
//  Not @MainActor — safe to run in extension process.
//

import Foundation

enum RecordingFetcher {
    static func fetchRecentRecordings(config: ServerConfig, limit: Int = 5) async -> [Recording] {
        await TopShelfSession.items(from: config, timeout: 15, waitsForConnectivity: true) { session in
            #if DISPATCHERPVR
            let items: [DispatcharrRecording] = try await session.list("/api/channels/recordings/")
            let recordings = items.map { $0.toRecording(positions: RecordingPositionStore()) }.filter { $0.recordingStatus == .ready }
            #else
            let response: RecordingListResponse = try await session.call("recording.list", ["filter": "ready"])
            let recordings = response.recordings ?? []
            #endif
            return Array(recordings.sorted { ($0.startTime ?? 0) > ($1.startTime ?? 0) }.prefix(limit))
        }
    }
}
