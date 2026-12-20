//
//  PlaybackIDTests.swift
//  NexusPVRTests
//
//  Telling a playback that goes on from a new one.
//

import Testing
import Foundation
@testable import NextPVR

struct PlaybackIDTests {

    private func url(_ string: String) -> URL { URL(string: string)! }

    @Test("A recording opened under another SID is the same playback")
    func recordingIgnoresTheAddress() {
        let first = PlaybackID(.recording(7), openedAt: url("http://pvr/live?recording=7&sid=aaa"))
        let again = PlaybackID(.recording(7), openedAt: url("http://pvr/live?recording=7&sid=bbb"))
        #expect(first == again)
    }

    @Test("A catch-up programme is the same playback whichever session feeds it")
    func catchupIgnoresTheSession() {
        let programme = PlaybackContent.catchup(channelUuid: "uuid-1", programStart: Date(timeIntervalSince1970: 1_000))
        #expect(PlaybackID(programme, openedAt: url("http://tv/proxy/catchup/uuid-1?session_id=a"))
                == PlaybackID(programme, openedAt: url("http://tv/proxy/catchup/uuid-1?session_id=b")))

        let next = PlaybackContent.catchup(channelUuid: "uuid-1", programStart: Date(timeIntervalSince1970: 4_600))
        #expect(PlaybackID(programme, openedAt: url("http://tv/proxy/catchup/uuid-1"))
                != PlaybackID(next, openedAt: url("http://tv/proxy/catchup/uuid-1")))
    }

    /// Dispatcharr's MPEG-TS address never changes, so the stream can go on.
    @Test("A live channel opened at the same address is the same playback")
    func liveAtTheSameAddress() {
        let address = url("http://tv/proxy/ts/stream/uuid-1")
        #expect(PlaybackID(.live(channelId: 1), openedAt: address) == PlaybackID(.live(channelId: 1), openedAt: address))
    }

    /// Opening the channel again released the stream behind the first address
    /// (NextPVR, Dispatcharr HLS): the running player has nothing left to read.
    @Test("A live channel opened at another address is another playback")
    func liveAtAnotherAddress() {
        #expect(PlaybackID(.live(channelId: 1), openedAt: url("http://pvr/live?channeloid=1&sid=aaa"))
                != PlaybackID(.live(channelId: 1), openedAt: url("http://pvr/live?channeloid=1&sid=bbb")))
    }

    @Test("Another source of a movie is another playback")
    func vodSource() {
        #expect(PlaybackID(.vod("movie"), openedAt: url("http://tv/proxy/vod/movie/movie"))
                != PlaybackID(.vod("movie"), openedAt: url("http://tv/proxy/vod/movie/movie?stream_id=2")))
    }

    /// Demo mode plays one clip for everything.
    @Test("Two contents at one address are two playbacks")
    func oneAddressForEverything() {
        let clip = url("http://demo/clip.mp4")
        #expect(PlaybackID(.live(channelId: 1), openedAt: clip) != PlaybackID(.live(channelId: 2), openedAt: clip))
        #expect(PlaybackID(.recording(1), openedAt: clip) != PlaybackID(.recording(2), openedAt: clip))
    }

    @Test("Playing something from its beginning is a new playback that starts the old one over")
    func startsOver() {
        let address = url("http://tv/file/7")
        let first = PlaybackID(.recording(7), openedAt: address)
        let restarted = PlaybackID(.recording(7), openedAt: address, restarts: 1)
        #expect(first != restarted)
        #expect(restarted.startsOver(first))
        #expect(!first.startsOver(first))
        #expect(!PlaybackID(.recording(8), openedAt: address, restarts: 1).startsOver(first))
    }
}
