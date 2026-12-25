//
//  CatchupPlaybackTests.swift
//  PVR Client
//
//  Opening a program from the archive of its channel
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct CatchupPlaybackTests {
    private let client = FakePVRClient()
    private let appState = AppState()
    private let start = Date(timeIntervalSince1970: 1_783_605_600)

    private var program: Program {
        Program(id: 5, name: "Late Movie", subtitle: nil, desc: nil,
                start: Int(start.timeIntervalSince1970), end: Int(start.timeIntervalSince1970) + 3600,
                genres: nil, channelId: 3)
    }

    @Test("The player gets the session's address, and what it takes to open the next one")
    func plays() async throws {
        client.streamURL = URL(string: "http://fake/proxy/catchup/1?session_id=session")
        let returnTime = Date()
        try await appState.playCatchup(
            program, on: Channel(id: 3, name: "Movies", number: 3), fromBeginning: false, guideReturnTime: returnTime,
            using: client
        )

        let playing = try #require(appState.nowPlaying)
        #expect(client.requests == ["catch-up uuid-3 2026-07-09T14:00:00Z"])
        #expect(playing.url == client.streamURL && playing.title == "Movies - Late Movie")
        #expect(playing.channelId == 3 && playing.catchupSessionId == "session")
        #expect(playing.catchupProgram == CatchupProgramContext(
            channelUuid: "uuid-3", programStart: start, programEnd: start.addingTimeInterval(3600)
        ))
        #expect(appState.isShowingPlayer && !appState.isPreparingStream && appState.catchupGuideReturnTime == returnTime)
    }

    @Test("A channel the catch-up API doesn't know can't be played")
    func unknownChannel() async {
        await #expect(throws: PVRClientError.self) {
            try await appState.playCatchup(
                program, on: Channel(id: 0, name: "?", number: 0), fromBeginning: false, using: client
            )
        }
        #expect(appState.nowPlaying == nil && client.requests.isEmpty)
    }

    @Test("A refused session leaves the player closed")
    func refused() async {
        await #expect(throws: PVRClientError.self) {
            try await appState.playCatchup(
                program, on: Channel(id: 3, name: "Movies", number: 3), fromBeginning: false, using: client
            )
        }
        #expect(!appState.isShowingPlayer && !appState.isPreparingStream)
    }
}
