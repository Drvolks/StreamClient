//
//  TopicsViewModelTests.swift
//  PVR ClientTests
//
//  Topic matches, and the recordings to come listed beside them
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct TopicsViewModelTests {
    private let channel = Channel(id: 1, name: "One", number: 1)

    @Test("Recordings to come are listed as programs, with the guide's flags")
    func recordingAsProgram() {
        var guideProgram = Program.fixture(id: 5, start: .at(20))
        guideProgram.flaggedNew = true
        let recording = Recording.fixture(id: 9, start: .at(20), minutes: 30, epgEventId: 5)

        let item = MatchingProgram(recording, on: channel, guideProgram: guideProgram)
        #expect(item?.program.id == 5)
        #expect(item?.program.endDate == .at(20, 30))
        #expect(item?.program.flaggedNew == true)
        #expect(item?.matchedKeyword == MatchingProgram.scheduledKeyword)
        #expect(MatchingProgram(recording, on: nil, guideProgram: nil) == nil)
    }

    @Test("Lists nothing until the guide is loaded, then the recordings to come")
    func loadsScheduled() async throws {
        let client = FakePVRClient()
        let cache = EPGCache()
        let model = TopicsViewModel()
        await model.load(using: client, cache: cache)
        #expect(model.matchingPrograms.isEmpty)

        await cache.loadData(using: NextPVRClient(config: ServerConfig(host: "demo", pin: "", useHTTPS: false)))
        let channel = try #require(cache.channels.first)
        client.recordings = [
            .fixture(id: 1, start: .at(21), channelId: channel.id, epgEventId: 50),
            .fixture(id: 2, start: .at(20), status: "recording", channelId: channel.id, epgEventId: 51),
            .fixture(id: 3, start: .at(19), status: "ready", channelId: channel.id, epgEventId: 52),
            .fixture(id: 4, start: .at(18), channelId: -1, epgEventId: 53),
        ]
        await model.load(using: client, cache: cache)

        let scheduled = model.matchingPrograms.filter { $0.matchedKeyword == MatchingProgram.scheduledKeyword }
        #expect(scheduled.map(\.program.id) == [51, 50])
        #expect(model.scheduledProgramIds == [50, 51, 53])
        #expect(!model.isLoading)
    }
}
