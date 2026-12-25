//
//  AppStatePlaybackTests.swift
//  NexusPVRTests
//
//  What opens in the player, and what is left when it closes
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct AppStatePlaybackTests {
    private let url = URL(string: "http://example.com/stream.ts")!
    private let guideReturnTime = Date(timeIntervalSince1970: 1_700_000_000)

    private func playCatchup(in state: AppState) {
        state.playStream(
            url: url, title: "Archived Show", channelId: 5, channelName: "ABC",
            catchupSessionId: "session-123", catchupGuideReturnTime: guideReturnTime
        )
    }

    @Test("playStream sets all playback state properties")
    func playStreamSetsState() {
        let state = AppState()
        state.playStream(
            url: url, title: "Test Show", recordingId: 42, resumePosition: 120, channelId: 5, channelName: "ABC",
            isRecordingInProgress: true, recordingStartTime: guideReturnTime
        )
        #expect(state.isShowingPlayer)
        #expect(state.nowPlaying?.url == url)
        #expect(state.nowPlaying?.title == "Test Show")
        #expect(state.nowPlaying?.recordingId == 42)
        #expect(state.nowPlaying?.resumePosition == 120)
        #expect(state.nowPlaying?.channelId == 5)
        #expect(state.nowPlaying?.channelName == "ABC")
        #expect(state.nowPlaying?.isRecordingInProgress == true)
        #expect(state.nowPlaying?.recordingStartTime == guideReturnTime)
    }

    @Test("Live playback has neither a recording nor a catch-up session")
    func playStreamMinimal() {
        let state = AppState()
        state.playStream(url: url, title: "Live TV")
        #expect(state.isShowingPlayer)
        #expect(state.nowPlaying?.title == "Live TV")
        #expect(state.nowPlaying?.recordingId == nil)
        #expect(state.nowPlaying?.catchupSessionId == nil)
    }

    @Test("Stopping clears what was playing")
    func stopPlaybackClearsState() {
        let state = AppState()
        state.playStream(url: url, title: "Show", recordingId: 1)
        state.stopPlayback()
        #expect(!state.isShowingPlayer)
        #expect(state.nowPlaying == nil)
    }

    @Test("Stopping catch-up keeps the guide's return time until it is used (#119)")
    func catchupGuideReturnTime() {
        let state = AppState()
        playCatchup(in: state)
        #expect(state.nowPlaying?.catchupSessionId == "session-123")

        state.stopPlayback()
        #expect(state.nowPlaying?.catchupSessionId == nil)
        state.clearCatchupGuideReturnTime(ifMatching: guideReturnTime.addingTimeInterval(60))
        #expect(state.catchupGuideReturnTime == guideReturnTime)
        state.clearCatchupGuideReturnTime(ifMatching: guideReturnTime)
        #expect(state.catchupGuideReturnTime == nil)
    }

    @Test("Hiding the player keeps what is playing")
    func dismissPlayerPreservesState() {
        let state = AppState()
        state.playStream(url: url, title: "Test", recordingId: 42)
        state.dismissPlayer()
        #expect(!state.isShowingPlayer)
        #expect(state.nowPlaying?.recordingId == 42)
        #expect(state.nowPlaying?.title == "Test")
    }

    @Test("Opening something else changes the playback's id, opening it again doesn't")
    func playbackIDFollowsTheContent() {
        let state = AppState()
        #expect(state.nowPlaying?.id == nil)

        state.playStream(url: url, title: "One", recordingId: 1)
        let first = state.nowPlaying?.id
        #expect(first == PlaybackID(.recording(1), openedAt: url))

        // Back from picture in picture, or opened again from a list.
        state.dismissPlayer()
        #expect(state.nowPlaying?.id == first)
        state.playStream(url: url, title: "One", recordingId: 1, resumePosition: 90)
        #expect(state.nowPlaying?.id == first)

        state.playStream(url: url, title: "Two", recordingId: 2)
        #expect(state.nowPlaying?.id != first)

        state.stopPlayback()
        #expect(state.nowPlaying?.id == nil)
    }

    @Test("Each request to play from the beginning is a new playback")
    func playingFromBeginningIsANewPlayback() throws {
        let state = AppState()
        state.playStream(url: url, title: "One", recordingId: 1)
        let first = try #require(state.nowPlaying?.id)

        state.playStream(url: url, title: "One", recordingId: 1, fromBeginning: true)
        let second = try #require(state.nowPlaying?.id)
        #expect(second.startsOver(first))

        state.playStream(url: url, title: "One", recordingId: 1, fromBeginning: true)
        let third = try #require(state.nowPlaying?.id)
        #expect(third.startsOver(second))

        // Opened again without asking to start over: that one goes on.
        state.playStream(url: url, title: "One", recordingId: 1, resumePosition: 90)
        #expect(state.nowPlaying?.id == third)
    }
}
