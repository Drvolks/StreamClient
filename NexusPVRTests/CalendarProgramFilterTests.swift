//
//  CalendarProgramFilterTests.swift
//  NexusPVRTests
//

import Foundation
import Testing
@testable import NextPVR

struct CalendarProgramFilterTests {
    private let channel = Channel(id: 1, name: "One", number: 1)

    private func item(_ id: Int, _ keyword: String) -> MatchingProgram {
        MatchingProgram(
            program: Program(id: id, name: "P\(id)", subtitle: nil, desc: nil, start: id * 100, end: id * 100 + 60, genres: nil, channelId: 1),
            channel: channel,
            matchedKeyword: keyword
        )
    }

    private var programs: [MatchingProgram] {
        [
            item(1, "News"),                              // topic match, scheduled
            item(1, MatchingProgram.scheduledKeyword),    // same program from the recordings list
            item(2, "News"),                              // topic match, not scheduled
            item(3, "Sports"),                            // topic match, scheduled
            item(4, MatchingProgram.scheduledKeyword),    // scheduled, no topic
        ]
    }

    private let scheduledIds: Set<Int> = [1, 3, 4]

    private func ids(_ filter: CalendarProgramFilter) -> [String] {
        filter.apply(to: programs, scheduledProgramIds: scheduledIds).map { "\($0.program.id)-\($0.matchedKeyword)" }
    }

    @Test("All topics keeps the topic entry of a program that is also a scheduled recording")
    func allDeduplicates() {
        #expect(ids(.init()) == ["1-News", "2-News", "3-Sports", "4-Scheduled"])
    }

    @Test("Scheduled only, all topics: every scheduled program once, topic colours kept")
    func scheduledOnlyAllTopics() {
        #expect(ids(.init(scheduledOnly: true)) == ["1-News", "3-Sports", "4-Scheduled"])
    }

    @Test("Scheduled only narrows a topic to its scheduled programs")
    func scheduledOnlyOneTopic() {
        #expect(ids(.init(keyword: "News", scheduledOnly: true)) == ["1-News"])
        #expect(ids(.init(keyword: "News")) == ["1-News", "2-News"])
    }

    @Test("A recordings-list entry counts as scheduled even before the ids load")
    func scheduledEntryWithoutIds() {
        let shown = CalendarProgramFilter(scheduledOnly: true)
            .apply(to: programs, scheduledProgramIds: [])
            .map(\.program.id)
        #expect(shown == [4])
    }
}
