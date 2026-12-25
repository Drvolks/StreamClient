//
//  AppState+Streams.swift
//  PVR Client
//
//  Asks the server for a stream, then plays it
//

import Foundation

extension AppState {
    /// Plays a recording from where it was left, or from its beginning.
    func play(_ recording: Recording, fromBeginning: Bool = false, using client: PVRClient) async throws {
        if fromBeginning {
            try await client.setRecordingPosition(recordingId: recording.id, positionSeconds: 0)
        }
        let url = try await preparingStream {
            try await client.recordingStreamURL(recordingId: recording.id)
        }
        playStream(
            url: url,
            title: recording.name,
            recordingId: recording.id,
            resumePosition: fromBeginning ? 0 : recording.playbackPosition,
            isRecordingInProgress: recording.recordingStatus == .recording,
            recordingStartTime: recording.startDate,
            fromBeginning: fromBeginning
        )
        if fromBeginning {
            NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
        }
    }

    /// Plays from its start a program on now that is being recorded.
    func playFromStart(recordingId: Int, title: String, using client: PVRClient) async throws {
        let url = try await preparingStream {
            try await client.recordingStreamURL(recordingId: recordingId)
        }
        playStream(url: url, title: title, recordingId: recordingId, fromBeginning: true)
    }

    /// Plays live the channel a recording is made on.
    func playLive(_ recording: Recording, using client: PVRClient) async throws {
        guard let channelId = recording.channelId else { return }
        try await playLive(
            channelId: channelId, name: recording.channel ?? "Channel \(channelId)",
            title: recording.name, using: client
        )
    }

    /// Plays a channel live, titled after `program`, what is on.
    func playLive(_ channel: Channel, program: String? = nil, using client: PVRClient) async throws {
        try await playLive(
            channelId: channel.id, name: channel.name,
            title: program.map { "\(channel.name) - \($0)" } ?? channel.name, using: client
        )
    }

    /// Plays what a Top Shelf link points at: `<scheme>://recording/12` or
    /// `<scheme>://channel/34`.
    func open(_ link: URL, using client: PVRClient) {
        guard let id = Int(link.lastPathComponent) else { return }
        perform { state in
            switch link.host {
            case "recording":
                let url = try await state.preparingStream { try await client.recordingStreamURL(recordingId: id) }
                state.playStream(url: url, title: "Recording", recordingId: id)
            case "channel":
                let name = try await client.getChannels().first { $0.id == id }?.name ?? "Channel \(id)"
                try await state.playLive(channelId: id, name: name, title: name, using: client)
            default:
                break
            }
        }
    }

    private func playLive(channelId: Int, name: String, title: String, using client: PVRClient) async throws {
        let url = try await preparingStream {
            try await client.liveStreamURL(channelId: channelId)
        }
        playStream(url: url, title: title, channelId: channelId, channelName: name)
    }
}
