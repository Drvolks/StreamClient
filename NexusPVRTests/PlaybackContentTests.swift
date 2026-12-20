//
//  PlaybackContentTests.swift
//  NexusPVRTests
//
//  What a player is playing, named by what it was opened with.
//

import Testing
import Foundation
@testable import NextPVR

struct PlaybackContentTests {

    private let download = UUID()
    private let programme = CatchupProgramContext(
        channelUuid: "uuid-1",
        programStart: Date(timeIntervalSince1970: 1_000),
        programEnd: Date(timeIntervalSince1970: 4_600)
    )

    @Test("Each kind of content is named by its own id")
    func namesEachKind() {
        #expect(PlaybackContent(downloadId: download) == .download(download))
        #expect(PlaybackContent(vodId: "movie") == .vod("movie"))
        #expect(PlaybackContent(recordingId: 7) == .recording(7))
        #expect(PlaybackContent(catchupProgram: programme)
                == .catchup(channelUuid: "uuid-1", programStart: programme.programStart))
        #expect(PlaybackContent(channelId: 3) == .live(channelId: 3))
        #expect(PlaybackContent() == .live(channelId: nil))
    }

    @Test("What keeps a position comes before the channel it came from")
    func prefersWhatKeepsAPosition() {
        #expect(PlaybackContent(downloadId: download, recordingId: 7) == .download(download))
        #expect(PlaybackContent(recordingId: 7, channelId: 3) == .recording(7))
        // Catch-up playback also carries its channel, for the watch history.
        #expect(PlaybackContent(catchupProgram: programme, channelId: 3) != .live(channelId: 3))
    }
}
