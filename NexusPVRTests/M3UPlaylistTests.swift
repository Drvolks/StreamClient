//
//  M3UPlaylistTests.swift
//  NexusPVRTests
//
//  The channels of an M3U playlist
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct M3UPlaylistTests {
    @Test("Reads names, numbers, logos, groups and stream ids")
    func channels() throws {
        let playlist = try M3UPlaylist(parsing: """
        #EXTM3U
        #EXTINF:-1 tvg-chno="12" tvg-name="News One" tvg-logo="http://example.com/1.png" group-title="News",Ignored
        http://example.com/proxy/ts/stream/abc-1
        #EXTINF:-1 tvg-id="7" group-title="Sports",Sports, Live

        #EXTGRP:Sports
        http://example.com/sports.ts
        #EXTINF:-1 group-title="News",Last
        """)
        #expect(playlist.channels.map(\.id) == [12, 7, 3])
        #expect(playlist.channels.map(\.name) == ["News One", "Sports, Live", "Last"])
        #expect(playlist.channels.map(\.groupId) == [1, 2, 1])
        #expect(playlist.channels.map(\.hasIcon) == [true, false, false])
        #expect(playlist.channels[1].streamURL == "http://example.com/sports.ts")
        #expect(playlist.channels[2].streamURL == nil)
        #expect(playlist.groups.map(\.name) == ["News", "Sports"])
        #expect(playlist.uuids == [12: "abc-1"])
        #expect(playlist.logoURLs == [12: "http://example.com/1.png"])
    }
}
