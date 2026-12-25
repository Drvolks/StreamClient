//
//  ActivePlayerSessionTests.swift
//  NexusPVRTests
//
//  The player that outlives its view during picture in picture: who takes it
//  over, what ends it, and what is saved when it ends.
//

import Testing
import Foundation
import SwiftUI
import MPVPixelBufferBridge
@testable import NextPVR

@MainActor
struct ActivePlayerSessionTests {

    /// A player without mpv, stopped at a known position.
    private final class StubPlayer: MPVPlayerCore, @unchecked Sendable {
        private(set) var isClosed = false
        override func getTimePosition() -> Double { isClosed ? 0 : 42 }
        override func getDuration() -> Double { isClosed ? 0 : 100 }
        override func destroy() {
            isClosed = true
            super.destroy()
        }
    }

    /// What the end handler of a playback without a view was told.
    private final class Ends {
        var positions: [Double?] = []
        var durations: [Double?] = []
        var count: Int { positions.count }
    }

    private let session = ActivePlayerSession()
    private let view = UUID()
    private let recording = PlaybackID(.recording(1), openedAt: URL(string: "http://pvr/1")!)
    private let other = PlaybackID(.recording(2), openedAt: URL(string: "http://pvr/2")!)

    /// Opens `playback` in the player view `owner`, the way `setup` does.
    @discardableResult
    private func open(_ playback: PlaybackID, owner: UUID) -> StubPlayer {
        #expect(!session.takeOver(playback, owner: owner))
        let player = StubPlayer(networkEventLogger: NetworkEventLog())
        session.createSession(playback, player: player,
                              bridge: MPVPixelBufferBridge(displayLayer: session.displayLayer))
        return player
    }

    /// Leaves the running playback to the picture-in-picture window.
    private func enterPictureInPicture(state: PlayerViewState = PlayerViewState()) -> Ends {
        let ends = Ends()
        session.isPiPActive = true
        session.continueWithoutView(state) { stoppedAt in
            ends.positions.append(stoppedAt?.position)
            ends.durations.append(stoppedAt?.duration)
        }
        return ends
    }

    // MARK: - Opening something

    @Test("The session knows what it plays and for which view")
    func knowsItsPlayback() {
        open(recording, owner: view)
        #expect(session.hasActiveSession)
        #expect(session.playback == recording)
        #expect(session.owner == view)
        #expect(session.viewState == nil)
    }

    @Test("Opening something else ends the playback in picture in picture and reports where it was")
    func openingAnotherEndsTheFirst() {
        let player = open(recording, owner: view)
        let ends = enterPictureInPicture()

        let nextView = UUID()
        #expect(!session.takeOver(other, owner: nextView))

        #expect(player.isClosed)
        #expect(!session.hasActiveSession)
        #expect(session.playback == nil)
        #expect(session.owner == nextView)
        #expect(!session.isPiPActive)
        #expect(ends.positions == [42])
        #expect(ends.durations == [100])
    }

    /// The player must be closed before the next one is created, and the app
    /// state is already the next playback's when the handler runs.
    @Test("The first playback has ended by the time its end is reported")
    func endIsReportedLast() {
        let player = open(recording, owner: view)
        var wasClosed = false
        session.continueWithoutView(PlayerViewState()) { _ in
            wasClosed = player.isClosed && !session.hasActiveSession
        }
        _ = session.takeOver(other, owner: UUID())
        #expect(wasClosed)
    }

    @Test("Starting the same thing over ends it without reporting a place to save")
    func startingOverReportsNoPosition() {
        let player = open(recording, owner: view)
        let ends = enterPictureInPicture()

        let restarted = PlaybackID(.recording(1), openedAt: URL(string: "http://pvr/1")!, restarts: 1)
        #expect(!session.takeOver(restarted, owner: UUID()))

        #expect(player.isClosed)
        #expect(ends.positions == [nil])
    }

    @Test("A playback replaced while its own view is on screen reports nothing: the view does it")
    func replacedWithItsViewOnScreen() {
        let player = open(recording, owner: view)
        #expect(!session.takeOver(other, owner: UUID()))
        #expect(player.isClosed)
    }

    // MARK: - Opening the same thing again

    @Test("Opening the same thing again takes the running player over")
    func reopeningTakesOver() {
        let player = open(recording, owner: view)
        let state = PlayerViewState(startTimeOffset: 3, catchupPlayedOffset: 60, catchupSessionId: "s1")
        let ends = enterPictureInPicture(state: state)

        let nextView = UUID()
        #expect(session.takeOver(recording, owner: nextView))

        #expect(session.player === player)
        #expect(!player.isClosed)
        #expect(session.owner == nextView)
        #expect(session.viewState == state)
        #expect(!session.isPiPActive)
        #expect(ends.count == 0)

        // The window closes a moment later, then the view ends the playback.
        session.pictureInPictureStopped()
        #expect(!player.isClosed)
        session.teardown()
        #expect(player.isClosed)
        #expect(ends.count == 0)
    }

    // MARK: - A live stream the client releases

    /// NextPVR stops the previous channel before it starts the next one.
    @Test("A window playing a live stream closes before the client stops that stream")
    func windowClosesBeforeItsStreamStops() {
        let address = URL(string: "http://pvr/live?channeloid=1&sid=\(UUID())")!
        let player = open(PlaybackID(.live(channelId: 1), openedAt: address), owner: view)
        let ends = enterPictureInPicture()

        NotificationCenter.default.post(name: .liveStreamWillStop, object: URL(string: "http://pvr/other")!)
        #expect(!player.isClosed)

        NotificationCenter.default.post(name: .liveStreamWillStop, object: address)
        #expect(player.isClosed)
        #expect(ends.count == 1)
    }

    @Test("A player on screen stays until the next one replaces it")
    func playerOnScreenOutlivesItsStream() {
        let address = URL(string: "http://pvr/live?channeloid=1&sid=\(UUID())")!
        let player = open(PlaybackID(.live(channelId: 1), openedAt: address), owner: view)
        NotificationCenter.default.post(name: .liveStreamWillStop, object: address)
        #expect(!player.isClosed)
        session.teardown()
    }

    // MARK: - The window's own buttons

    @Test("Closing the window ends the playback and reports where it was, once")
    func closingTheWindow() {
        let player = open(recording, owner: view)
        let ends = enterPictureInPicture()

        session.pictureInPictureStopped()
        session.teardown()

        #expect(player.isClosed)
        #expect(!session.hasActiveSession)
        #expect(ends.positions == [42])
    }

    @Test("Going back to the full player asks for a view and keeps the playback")
    func restoring() {
        let player = open(recording, owner: view)
        let ends = enterPictureInPicture()
        var requests = 0
        let observer = NotificationCenter.default.addObserver(
            forName: .restoreFromPiP, object: nil, queue: nil
        ) { _ in MainActor.assumeIsolated { requests += 1 } }
        defer { NotificationCenter.default.removeObserver(observer) }

        session.pictureInPictureWantsView()
        session.pictureInPictureStopped()
        #expect(requests == 1)
        #expect(!player.isClosed)

        #expect(session.takeOver(recording, owner: UUID()))
        #expect(session.player === player)
        #expect(ends.count == 0)

        // AVKit asks once more when the window closes because of that view.
        session.pictureInPictureWantsView()
        #expect(requests == 1)
    }

    @Test("A window that closes while a view has the player ends nothing")
    func windowClosesWithAViewOnScreen() {
        let player = open(recording, owner: view)
        session.isPiPActive = true
        session.pictureInPictureStopped()
        #expect(!player.isClosed)
        #expect(!session.isPiPActive)
        session.teardown()
    }

    /// In picture in picture again, after a first round trip.
    @Test("Closing the window works after the player has come back once")
    func secondPictureInPicture() {
        let player = open(recording, owner: view)
        _ = enterPictureInPicture()
        session.pictureInPictureWantsView()
        session.pictureInPictureStopped()
        #expect(session.takeOver(recording, owner: UUID()))

        let ends = enterPictureInPicture()
        session.pictureInPictureStopped()
        #expect(player.isClosed)
        #expect(ends.positions == [42])
    }

    // MARK: - Player views

    #if !os(macOS)
    /// SwiftUI takes the old view apart after it has built the new one.
    @Test("Removing the previous player view leaves the next playback alone")
    func oldViewCleanup() {
        let oldView = MPVPlayerPixelBufferView(session: session, networkEventLogger: NetworkEventLog())
        oldView.setup(recording, owner: view, options: MPVPlayerOptions(), errorBinding: .constant(nil), callbacks: MPVPlayerCallbacks())
        #expect(!oldView.isReconnected)

        let newView = MPVPlayerPixelBufferView(session: session, networkEventLogger: NetworkEventLog())
        newView.setup(other, owner: UUID(), options: MPVPlayerOptions(), errorBinding: .constant(nil), callbacks: MPVPlayerCallbacks())
        #expect(!newView.isReconnected)
        let player = session.player

        oldView.cleanup()
        #expect(session.playback == other)
        #expect(session.hasActiveSession)
        #expect(session.player === player)

        newView.cleanup()
        #expect(!session.hasActiveSession)
    }

    @Test("A view opened on the running playback keeps its player and leaves the loading to it")
    func viewTakesOver() {
        let firstView = MPVPlayerPixelBufferView(session: session, networkEventLogger: NetworkEventLog())
        firstView.setup(recording, owner: view, options: MPVPlayerOptions(), errorBinding: .constant(nil), callbacks: MPVPlayerCallbacks())
        let player = session.player
        let ends = enterPictureInPicture()
        firstView.cleanup()
        #expect(session.player === player)

        let secondView = MPVPlayerPixelBufferView(session: session, networkEventLogger: NetworkEventLog())
        secondView.setup(recording, owner: UUID(), options: MPVPlayerOptions(), errorBinding: .constant(nil), callbacks: MPVPlayerCallbacks())
        #expect(secondView.isReconnected)
        #expect(session.player === player)

        secondView.cleanup()
        #expect(!session.hasActiveSession)
        #expect(ends.count == 0)
    }
    #endif
}
