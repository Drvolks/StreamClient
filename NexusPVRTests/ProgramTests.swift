//
//  ProgramTests.swift
//  NexusPVRTests
//
//  Program computed properties and helpers
//

import Foundation
import Testing
@testable import NextPVR

struct ProgramTests {
    private static let marked = "Sample Show \u{1D3A}\u{1D49}\u{02B7}"

    /// On a fixed clock, starting and ending `minutes` from now.
    private func program(from start: Double, to end: Double, name: String = "Show") -> Program {
        .fixture(name: name, start: Date().addingTimeInterval(start * 60), minutes: end - start)
    }

    @Test("The length is in seconds, and in whole minutes")
    func duration() {
        #expect(program(from: 0, to: 90).duration == 5400)
        #expect(program(from: 0, to: 90).durationMinutes == 90)
    }

    @Test("Progress goes from 0 to 1, whatever the time asked for", arguments: [(-5, 15, 0.25), (-60, -30, 1), (30, 60, 0)])
    func progress(start: Double, end: Double, expected: Double) {
        // The guide's whole seconds make it land near the exact value.
        #expect(abs(program(from: start, to: end).progress() - expected) < 0.01)
        #expect(program(from: -5, to: 5).progress(at: .now.addingTimeInterval(10_000)) == 1)
    }

    @Test("On air between its start and its end", arguments: [
        (-1, 1, true, false), (-60, -30, false, true), (30, 60, false, false)
    ])
    func airing(start: Double, end: Double, isAiring: Bool, hasEnded: Bool) {
        let program = program(from: start, to: end)
        #expect(program.isCurrentlyAiring == isAiring)
        #expect(program.hasEnded == hasEnded)
    }

    @Test("The title's marker makes it new, and isn't part of the name", arguments: [(marked, true), ("Sample Show", false)])
    func newMarker(name: String, isNew: Bool) {
        let upcoming = program(from: 30, to: 60, name: name)
        #expect(upcoming.isNew == isNew)
        #expect(upcoming.shouldShowNewBadge == isNew)
        #expect(upcoming.cleanName == "Sample Show")
        #expect(!program(from: -60, to: -30, name: name).shouldShowNewBadge)
    }

    @Test("Flagged programs lose their badges once they have ended")
    func flaggedBadgesHiddenWhenEnded() {
        var ended = program(from: -60, to: -30)
        ended.flaggedNew = true
        ended.flaggedLive = true
        #expect(ended.isNew && ended.isLiveBroadcast)
        #expect(!ended.shouldShowNewBadge && !ended.shouldShowLiveBadge)
    }

    @Test("The season and episode come from the guide, else from the name")
    func seriesInfo() {
        let explicit = Program(
            id: 1, name: "Show", subtitle: nil, desc: nil, start: 0, end: 100, genres: nil, channelId: 1, season: 3, episode: 7
        ).seriesInfo
        #expect(explicit?.season == 3 && explicit?.episode == 7)
        #expect(explicit?.seriesName == "Show")
        let parsed = program(from: 0, to: 1, name: "Sample Show S02E05").seriesInfo
        #expect(parsed?.season == 2 && parsed?.episode == 5)
        #expect(program(from: 0, to: 1, name: "Random Show").seriesInfo == nil)
    }

    @Test("Decodes with either set of key names", arguments: [
        #"{"event_id": 42, "title": "Sample", "start_time": 1000, "end_time": 2000}"#,
        #"{"id": 42, "name": "Sample", "start": 1000, "end": 2000}"#
    ])
    func decoding(json: String) throws {
        let program = try JSONDecoder().decode(Program.self, from: Data(json.utf8))
        #expect(program.id == 42)
        #expect(program.name == "Sample")
        #expect(program.start == 1000 && program.end == 2000)
    }

    @Test("A recording finds its guide program by id, then by name and nearest start")
    func programForRecording() {
        func airing(_ id: Int, _ name: String, _ start: Int) -> Program {
            .fixture(id: id, name: name, start: Date(timeIntervalSince1970: TimeInterval(start)), minutes: 2)
        }
        func recording(event: Int?) -> Recording {
            Recording(id: 9, name: "Show", startTime: 100, duration: 150, channelId: 1, epgEventId: event)
        }
        let guide = [airing(1, "Show", 100), airing(2, "Show", 200), airing(3, "Other", 120)]
        #expect(guide.airing(recordedBy: recording(event: 2))?.id == 2)
        #expect(guide.airing(recordedBy: recording(event: nil))?.id == 1)
        #expect(guide.airing(recordedBy: recording(event: 3))?.id == 1)
        #expect([airing(1, "Other", 100)].airing(recordedBy: recording(event: 1)) == nil)
    }
}
