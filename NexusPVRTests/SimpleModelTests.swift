//
//  SimpleModelTests.swift
//  NexusPVRTests
//
//  Tests for small models and enums: SubtitleMode,
//  ChannelGroup, ChannelProfile, RecordingsFilter, WatchedChannel.
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct SimpleModelTests {

    // MARK: - SubtitleMode

    @Test("SubtitleMode round-trips via raw value and Codable")
    func subtitleModeCodable() throws {
        for mode in SubtitleMode.allCases {
            let data = try JSONEncoder().encode(mode)
            let decoded = try JSONDecoder().decode(SubtitleMode.self, from: data)
            #expect(decoded == mode)
        }
    }

    @Test("SubtitleMode has manual and auto cases")
    func subtitleModeCases() {
        #expect(SubtitleMode.allCases.contains(.manual))
        #expect(SubtitleMode.allCases.contains(.auto))
        #expect(SubtitleMode.allCases.count == 2)
    }

    // MARK: - ChannelGroup

    @Test("ChannelGroup decodes id and name")
    func channelGroupDecode() throws {
        let json = #"{"id": 3, "name": "Sports"}"#
        let g = try JSONDecoder().decode(ChannelGroup.self, from: Data(json.utf8))
        #expect(g.id == 3)
        #expect(g.name == "Sports")
    }

    // MARK: - ChannelProfile

    @Test("ChannelProfile decodes id, name, and channels list")
    func channelProfileDecode() throws {
        let json = #"{"id": 1, "name": "Favorites", "channels": [10, 20, 30]}"#
        let p = try JSONDecoder().decode(ChannelProfile.self, from: Data(json.utf8))
        #expect(p.id == 1)
        #expect(p.name == "Favorites")
        #expect(p.channels == [10, 20, 30])
    }

    @Test("ChannelProfile decodes empty channels array")
    func channelProfileEmpty() throws {
        let json = #"{"id": 2, "name": "None", "channels": []}"#
        let p = try JSONDecoder().decode(ChannelProfile.self, from: Data(json.utf8))
        #expect(p.channels.isEmpty)
    }

    // MARK: - RecordingsFilter

    @Test("RecordingsFilter raw values match labels")
    func recordingsFilterRawValues() {
        #expect(RecordingsFilter.completed.rawValue == "Completed")
        #expect(RecordingsFilter.recording.rawValue == "Recording")
        #expect(RecordingsFilter.scheduled.rawValue == "Scheduled")
    }

    @Test("RecordingsFilter identifier equals raw value")
    func recordingsFilterIdentifier() {
        #expect(RecordingsFilter.completed.id == "Completed")
        #expect(RecordingsFilter.scheduled.id == "Scheduled")
    }

    // MARK: - WatchedChannel

    @Test("WatchedChannel is Codable and Equatable")
    func watchedChannelCodable() throws {
        let a = WatchedChannel(channelId: 5, channelName: "ABC")
        let b = WatchedChannel(channelId: 5, channelName: "ABC")
        #expect(a == b)

        let data = try JSONEncoder().encode(a)
        let decoded = try JSONDecoder().decode(WatchedChannel.self, from: data)
        #expect(decoded == a)
    }
}
