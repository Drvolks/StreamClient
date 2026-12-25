//
//  ProgramDetailViewModelTests.swift
//  PVR ClientTests
//
//  What a program's details know of its recordings, and how they change them
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct ProgramDetailViewModelTests {
    private let client = FakePVRClient()
    private let start = Date.at(20)

    private func model(name: String = "Show S01E02", onRecordingChanged: (() -> Void)? = nil) -> ProgramDetailViewModel {
        ProgramDetailViewModel(
            ProgramDetail(program: .fixture(id: 5, name: name, start: start), channel: Channel(id: 1, name: "One", number: 1)),
            onRecordingChanged: onRecordingChanged
        )
    }

    @Test("Finds the program's recording, and tells one in progress from one to come")
    func findsRecording() async {
        client.recordings = [.fixture(id: 9, start: start, epgEventId: 5)]
        let model = model()
        await model.load(using: client)
        #expect(model.isScheduled)
        #expect(model.recordingInProgress == nil)

        client.recordings = [.fixture(id: 9, start: start, status: "recording", epgEventId: 5)]
        await model.load(using: client)
        #expect(model.recordingInProgress?.id == 9)
    }

    @Test("A recording that is done doesn't count as scheduled, but can be watched")
    func findsEarlierAiring() async {
        client.recordings = [
            .fixture(id: 1, name: "Other", start: start, status: "ready"),
            .fixture(id: 2, name: "Show S01E02", start: start, status: "ready", channelId: 7),
            .fixture(id: 3, name: "show s01e02 ", start: start, status: "ready", channelId: 1),
        ]
        let model = model()
        await model.load(using: client)
        #expect(!model.isScheduled)
        #expect(model.completedRecording?.id == 3)
    }

    @Test("Keeps what it knew when the server can't be asked")
    func keepsStateOnFailure() async {
        client.error = .invalidResponse
        let detail = ProgramDetail(
            program: .fixture(id: 5, start: start), channel: Channel(id: 1, name: "One", number: 1), recordingId: 9
        )
        let model = ProgramDetailViewModel(detail)
        await model.load(using: client)
        #expect(model.isScheduled)
    }

    @Test("Finds the series' rule by name, unless it is off or the program is no episode")
    func findsSeriesRule() async {
        client.rules = [RecurringRecording(id: 40, name: "Show S01E02", channelID: nil, channel: nil, enabled: false)]
        let model = model()
        await model.load(using: client)
        #expect(!model.isSeriesScheduled)

        client.rules.append(RecurringRecording(id: 41, name: "show s01e02", channelID: nil, channel: nil, enabled: nil))
        await model.load(using: client)
        #expect(model.isSeriesScheduled)

        client.rules = [RecurringRecording(id: 42, name: "Film", channelID: nil, channel: nil, enabled: true)]
        let film = self.model(name: "Film")
        await film.load(using: client)
        #expect(!film.isSeriesScheduled)
    }

    @Test("Recording and cancelling ask the server, then tell the page")
    func recordAndCancel() async throws {
        var changes = 0
        let model = model { changes += 1 }

        client.recordings = [.fixture(id: 9, start: start, epgEventId: 5)]
        try await model.record(using: client)
        #expect(model.isScheduled)

        try await model.cancelRecording(using: client)
        #expect(!model.isScheduled)
        #expect(client.requests == ["record 5", "cancel 9"])
        #expect(changes == 2)
    }

    @Test("Cancelling the series removes its rule, not one recording")
    func cancelSeries() async throws {
        var recording = Recording.fixture(id: 9, start: start, epgEventId: 5)
        recording.recurringParent = 41
        client.recordings = [recording]
        let model = model()
        await model.load(using: client)
        #expect(model.isSeriesScheduled)

        try await model.cancelSeries(using: client)
        #expect(client.requests == ["cancel series 41"])
        #expect(!model.isSeriesScheduled)
        #expect(!model.isScheduled)
    }

    @Test("A refusal is thrown to the button, and nothing changes")
    func failure() async {
        client.error = .invalidResponse
        let model = model()
        await #expect(throws: PVRClientError.self) { try await model.recordSeries(using: client) }
        #expect(!model.isScheduled)
    }
}
