//
//  ChannelsViewModel.swift
//  PVR Client
//
//  What is on the channels, and what their cards can do with it
//

import Foundation
import Combine

@MainActor
final class ChannelsViewModel: ObservableObject, ActionRunner {
    /// Moves on once a minute, so progress bars advance and programs flip over.
    @Published private(set) var now = Date()
    @Published private(set) var recordings = RecordingIndex()
    @Published var programDetail: ProgramDetail?
    @Published var actionError: String?

    func keepTime() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))
            now = Date()
        }
    }

    /// For the REC badges; the cards go without when it fails.
    func loadRecordings(using client: some PVRClientProtocol) async {
        guard let recordings = try? await client.everyRecording() else { return }
        self.recordings = RecordingIndex(recordings)
    }

    /// Re-fetches channels and guide, so channels added on the server appear
    /// without restarting the app (#118).
    func refresh(_ epgCache: EPGCache, using client: PVRClient) async {
        await epgCache.refresh(using: client)
        await loadRecordings(using: client)
        now = Date()
    }

    /// Coming back to the page after a while leaves the cards on stale
    /// programs (#166): re-fetches the guide when it is old enough.
    func resume(_ epgCache: EPGCache, using client: PVRClient, refetchesGuide: Bool = true) {
        now = Date()
        Task {
            if refetchesGuide, epgCache.shouldRefreshOnActivation(using: client) {
                await refresh(epgCache, using: client)
            } else {
                await loadRecordings(using: client)
            }
        }
    }

    // MARK: - Actions

    func watch(_ channel: Channel, program: Program?, in appState: AppState, using client: PVRClient) {
        perform { _ in try await appState.playLive(channel, program: program?.name ?? "Live", using: client) }
    }

    /// Catch-up can restart the program on now; otherwise its recording in
    /// progress can be played from its start.
    func canStartOver(_ program: Program, on channel: Channel) -> Bool {
        channel.canStartOver(program) || recordings[program]?.recordingStatus == .recording
    }

    func startOver(_ program: Program, on channel: Channel, in appState: AppState, using client: PVRClient) {
        perform {
            if channel.canStartOver(program) {
                return try await appState.playCatchup(program, on: channel, fromBeginning: true, using: client)
            }
            guard let recording = $0.recordings[program], recording.recordingStatus == .recording else { return }
            try await appState.playFromStart(recordingId: recording.id, title: program.name, using: client)
        }
    }

    /// Records the program, or cancels its recording.
    func toggleRecording(_ program: Program, on channel: Channel, using client: some PVRClientProtocol) {
        perform {
            if let recording = $0.recordings[program] {
                try await client.cancelRecording(recordingId: recording.id)
            } else {
                try await client.scheduleRecording(program: program, channel: channel)
            }
            // Reloads this page's REC badges and any other open list.
            NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
        }
    }
}
