//
//  PlayerDepartureTests.swift
//  NexusPVRTests
//
//  What a player view may still touch when it goes away.
//

import Testing
import Foundation
@testable import NextPVR

struct PlayerDepartureTests {

    private let playingA = PlaybackID(.recording(1), openedAt: URL(string: "http://pvr/1")!)
    private let playingB = PlaybackID(.recording(2), openedAt: URL(string: "http://pvr/2")!)

    /// Departure of a view that was playing A.
    private func departure(
        shown: PlaybackID?,
        running: PlaybackID?,
        isOwner: Bool = true,
        isPiPActive: Bool = false
    ) -> PlayerDeparture {
        .resolve(playback: playingA, shown: shown, running: running, isOwner: isOwner, isPiPActive: isPiPActive)
    }

    @Test("Closing the player closes the playback")
    func closed() {
        #expect(departure(shown: nil, running: playingA) == .closed)
        // The player itself can be gone before the view is told.
        #expect(departure(shown: nil, running: nil) == .closed)
    }

    /// The system can take the player off screen without the app asking.
    @Test("A player dismissed while the app still shows it closes too")
    func dismissedBySystem() {
        #expect(departure(shown: playingA, running: playingA) == .closed)
    }

    @Test("Entering picture in picture leaves the playback running")
    func pictureInPicture() {
        #expect(departure(shown: nil, running: playingA, isPiPActive: true) == .pictureInPicture)
    }

    @Test("Opening something else replaces the playback")
    func replaced() {
        // SwiftUI has built the next view already…
        #expect(departure(shown: playingB, running: playingB, isOwner: false) == .replaced)
        // …or not yet, or macOS, where the session has no player.
        #expect(departure(shown: playingB, running: playingA) == .replaced)
        #expect(departure(shown: playingB, running: nil) == .replaced)
    }

    @Test("The picture-in-picture window of the next playback is not this view's")
    func replacedByAPlaybackInPiP() {
        #expect(departure(shown: nil, running: playingB, isOwner: false, isPiPActive: true) == .closed)
    }

    @Test("A view whose player went to another view of the same playback leaves it alone")
    func takenOver() {
        #expect(departure(shown: playingA, running: playingA, isOwner: false) == .takenOver)
        #expect(departure(shown: nil, running: playingA, isOwner: false, isPiPActive: true) == .takenOver)
    }
}
