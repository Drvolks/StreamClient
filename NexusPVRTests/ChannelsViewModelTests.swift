//
//  ChannelsViewModelTests.swift
//  NexusPVRTests
//
//  The actions of the channel cards
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct ChannelsViewModelTests {
    private let channel = Channel(id: 1, name: "One", number: 1)
    private let client = FakePVRClient()
    private let program = Program.fixture(id: 5, start: .now)

    @Test("A program being recorded can start over, and be cancelled")
    func recordedProgram() async throws {
        let model = ChannelsViewModel()
        #expect(!model.canStartOver(program, on: channel))
        client.recordings = [.fixture(id: 9, start: program.startDate, status: "recording", channelId: 1, epgEventId: 5)]
        await model.loadRecordings(using: client)
        #expect(model.canStartOver(program, on: channel))

        model.toggleRecording(program, on: channel, using: client)
        try await waitUntil { !client.requests.isEmpty }
        #expect(client.requests == ["cancel 9"])
    }

    @Test("Another program is recorded")
    func record() async throws {
        let model = ChannelsViewModel()
        model.toggleRecording(program, on: channel, using: client)
        try await waitUntil { !client.requests.isEmpty }
        #expect(client.requests == ["record 5"])
    }

    @Test("What goes wrong is shown, and the badges known stay")
    func failure() async throws {
        let model = ChannelsViewModel()
        client.recordings = [.fixture(id: 9, start: program.startDate, epgEventId: 5)]
        await model.loadRecordings(using: client)
        client.error = .invalidResponse
        await model.loadRecordings(using: client)
        #expect(model.recordings[program]?.id == 9)

        model.toggleRecording(program, on: channel, using: client)
        try await waitUntil { model.actionError != nil }
        #expect(model.actionError == PVRClientError.invalidResponse.localizedDescription)
    }
}
