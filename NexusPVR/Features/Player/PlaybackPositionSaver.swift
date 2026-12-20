//
//  PlaybackPositionSaver.swift
//  nextpvr-apple-client
//
//  Saves how far a playback got — extracted from PlayerView.swift, since a
//  picture-in-picture window closes when there is no player view.
//

import Foundation

/// Saves how far a playback got, where its content keeps its position: the
/// download's sidecar, this device for VOD, the client for recordings. Live TV
/// and catch-up have none.
@MainActor
struct PlaybackPositionSaver {
    let content: PlaybackContent
    let isRecordingInProgress: Bool
    let setRecordingPosition: @MainActor (_ recordingId: Int, _ seconds: Int) async -> Void
    var vodDefaults: UserDefaults = .standard

    /// Returns the request when saving takes one, for a caller that has to see
    /// it through.
    @discardableResult
    func save(position: Double, duration: Double) -> Task<Void, Never>? {
        switch content {
        case .download(let id):
            // A local file: hand the position to whoever owns the library.
            guard position > 0 else { return nil }
            NotificationCenter.default.post(
                name: .downloadPositionDidChange,
                object: nil,
                userInfo: ["downloadId": id, "position": position]
            )
            return nil

        case .vod(let uuid):
            // Dispatcharr keeps no VOD position; remember it on this device.
            recordVOD(uuid, position: Int(position), duration: Int(duration))
            return nil

        case .recording(let id):
            let seconds = Int(position)
            print("[Player] savePlaybackPosition: id=\(id) pos=\(seconds) dur=\(Int(duration))")
            // Don't save if we're at the very beginning
            guard seconds > 10 else { return nil }
            // If near the end, mark as fully watched instead (but not for in-progress recordings)
            if !isRecordingInProgress && duration > 0 && Double(seconds) > duration - 30 {
                return markAsWatched(position: position, duration: duration)
            }
            return Task { await setRecordingPosition(id, seconds) }

        case .catchup, .live:
            return nil
        }
    }

    @discardableResult
    func markAsWatched(position: Double, duration: Double) -> Task<Void, Never>? {
        switch content {
        case .vod(let uuid):
            if duration > 0 {
                recordVOD(uuid, position: Int(duration), duration: Int(duration))
            }
            return nil

        case .recording(let id):
            // Set position to full duration to mark as watched
            let watchedPosition = Int(duration > 0 ? duration : position)
            return Task {
                await setRecordingPosition(id, watchedPosition)
                print("[Player] Marked recording \(id) as watched")
                // Notify recordings list to refresh
                NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
            }

        case .download, .catchup, .live:
            return nil
        }
    }

    private func recordVOD(_ uuid: String, position: Int, duration: Int) {
        var store = VODProgressStore.load(from: vodDefaults)
        store.record(uuid: uuid, position: position, duration: duration)
        store.save(to: vodDefaults)
        NotificationCenter.default.post(name: .vodProgressDidChange, object: nil)
    }
}
