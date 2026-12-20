//
//  PlaybackPositionSaverTests.swift
//  NexusPVRTests
//
//  Where the position of a playback goes, and when it counts as watched.
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct PlaybackPositionSaverTests {

    /// Records the positions sent for recordings.
    private final class Client {
        var positions: [String] = []
    }

    private let client = Client()

    private func saver(_ content: PlaybackContent, isRecordingInProgress: Bool = false,
                       vodDefaults: UserDefaults = .standard) -> PlaybackPositionSaver {
        PlaybackPositionSaver(
            content: content,
            isRecordingInProgress: isRecordingInProgress,
            setRecordingPosition: { [client] id, seconds in client.positions.append("\(id)=\(seconds)") },
            vodDefaults: vodDefaults
        )
    }

    // MARK: - Recordings

    @Test("A recording's position goes to the client")
    func recording() async {
        await saver(.recording(7)).save(position: 42.9, duration: 600)?.value
        #expect(client.positions == ["7=42"])
    }

    @Test("The first seconds of a recording aren't worth a position")
    func recordingBarelyStarted() {
        #expect(saver(.recording(7)).save(position: 10.5, duration: 600) == nil)
        #expect(client.positions.isEmpty)
    }

    @Test("The last seconds of a recording count as watched")
    func recordingNearlyOver() async {
        await saver(.recording(7)).save(position: 580, duration: 600)?.value
        #expect(client.positions == ["7=600"])
    }

    @Test("A recording in progress is never watched to the end")
    func recordingInProgress() async {
        await saver(.recording(7), isRecordingInProgress: true).save(position: 580, duration: 600)?.value
        #expect(client.positions == ["7=580"])
    }

    @Test("Marking a recording watched uses its duration, or the position without one")
    func markRecordingAsWatched() async {
        await saver(.recording(7)).markAsWatched(position: 300, duration: 600)?.value
        await saver(.recording(8)).markAsWatched(position: 300, duration: 0)?.value
        #expect(client.positions == ["7=600", "8=300"])
    }

    // MARK: - VOD

    @Test("A movie's position stays on this device, under its own id")
    func vod() throws {
        let suite = "PlaybackPositionSaverTests.vod"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(saver(.vod("movie-a"), vodDefaults: defaults).save(position: 90, duration: 600) == nil)
        #expect(saver(.vod("movie-b"), vodDefaults: defaults).save(position: 30, duration: 600) == nil)

        let store = VODProgressStore.load(from: defaults)
        #expect(store.entries["movie-a"]?.position == 90)
        #expect(store.entries["movie-a"]?.duration == 600)
        #expect(store.entries["movie-b"]?.position == 30)
        #expect(client.positions.isEmpty)
    }

    @Test("Marking a movie watched puts it at its end")
    func markVODAsWatched() throws {
        let suite = "PlaybackPositionSaverTests.vodWatched"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        saver(.vod("movie-a"), vodDefaults: defaults).markAsWatched(position: 90, duration: 600)
        #expect(VODProgressStore.load(from: defaults).entries["movie-a"]?.position == 600)
    }

    // MARK: - Downloads

    /// `DownloadManager` owns the file's sidecar and listens for this.
    @Test("A download's position is announced under its own id")
    func download() async {
        let id = UUID()
        await confirmation { announced in
            let observer = NotificationCenter.default.addObserver(
                forName: .downloadPositionDidChange, object: nil, queue: nil
            ) { note in
                guard note.userInfo?["downloadId"] as? UUID == id else { return }
                #expect(note.userInfo?["position"] as? Double == 42.5)
                announced()
            }
            defer { NotificationCenter.default.removeObserver(observer) }
            saver(.download(id)).save(position: 0, duration: 600)
            saver(.download(id)).save(position: 42.5, duration: 600)
        }
    }

    // MARK: - No position to keep

    @Test("Live TV and catch-up keep no position", arguments: [
        PlaybackContent.live(channelId: 1),
        .catchup(channelUuid: "uuid", programStart: Date(timeIntervalSince1970: 1_000)),
    ])
    func nothingToSave(content: PlaybackContent) {
        #expect(saver(content).save(position: 300, duration: 600) == nil)
        #expect(saver(content).markAsWatched(position: 300, duration: 600) == nil)
        #expect(client.positions.isEmpty)
    }
}
