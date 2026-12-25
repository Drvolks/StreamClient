//
//  RecordingIndexTests.swift
//  PVR ClientTests
//
//  Finding the recording of a program
//

import Foundation
import Testing
@testable import NextPVR

struct RecordingIndexTests {
    private let program = Program.fixture(id: 42, name: "The Show", start: .at(20))

    @Test("By the guide's event id first")
    func byEventId() {
        let index = RecordingIndex([
            .fixture(id: 1, name: "The Show", start: .at(20)),
            .fixture(id: 2, name: "Renamed", start: .at(19, 58), epgEventId: 42)
        ])
        #expect(index[program]?.id == 2)
    }

    @Test("Else by name and start, whatever the case")
    func byNameAndStart() {
        #expect(RecordingIndex([.fixture(id: 3, name: "THE SHOW", start: .at(20))])[program]?.id == 3)
        #expect(RecordingIndex([.fixture(name: "The Show", start: .at(21))])[program] == nil)
        #expect(RecordingIndex()[program] == nil)
    }

    @Test("The first of several wins")
    func duplicates() {
        let index = RecordingIndex([
            .fixture(id: 1, start: .at(20), epgEventId: 42), .fixture(id: 2, start: .at(20), epgEventId: 42)
        ])
        #expect(index[program]?.id == 1)
    }
}
