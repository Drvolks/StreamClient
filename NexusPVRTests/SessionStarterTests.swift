//
//  SessionStarterTests.swift
//  NexusPVRTests
//
//  Signing in at launch and when the app comes back
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct SessionStarterTests {
    private let client = FakePVRClient()
    private let session = SessionStarter(retryDelays: [0, 0])

    init() {
        client.isAuthenticated = false
    }

    /// Starts, and tells whether the data was loaded.
    private func start(isLoaded: Bool = false) async -> Bool {
        var isDataLoaded = false
        session.start(client: client, isLoaded: isLoaded) { isDataLoaded = true }
        await session.task?.value
        return isDataLoaded
    }

    @Test("Signs in again after a passing failure, then loads")
    func retries() async {
        client.signInErrors = [PVRClientError.invalidResponse, PVRClientError.rateLimited(retryAfter: -1)]
        #expect(await start())
        #expect(client.signIns == 3 && session.signInError == nil)
    }

    @Test("Gives up after the last delay, without an alert")
    func givesUp() async {
        client.signInErrors = Array(repeating: PVRClientError.invalidResponse, count: 5)
        #expect(await start() == false)
        #expect(client.signIns == 3 && session.signInError == nil)
    }

    @Test("Rejected credentials aren't tried again, and the user is told")
    func rejectedCredentials() async {
        client.signInErrors = [PVRClientError.authenticationFailed]
        #expect(await start() == false)
        #expect(client.signIns == 1)
        #expect(session.signInError?.contains("PIN") == true)
    }

    @Test("Nothing starts twice for the same server, unless it is forgotten")
    func startsOnce() async {
        #expect(await start())
        #expect(await start(isLoaded: true) == false)
        #expect(await start(isLoaded: false))
        session.cancel()
        #expect(await start(isLoaded: true))
        client.updateConfig(ServerConfig(host: "other"))
        #expect(await start(isLoaded: true))
    }

    /// Signing in again rotates the SID that owns the `/live` handle, and
    /// NextPVR would delete the timeshift buffer ~15s later (#133).
    @Test("The session isn't renewed while a live stream is open")
    func resumeSkippedDuringLiveStream() async throws {
        client.hasActiveLiveStream = true
        session.resume(client: client)
        try await Task.sleep(for: .milliseconds(100))
        #expect(client.signIns == 0)
        client.hasActiveLiveStream = false
        client.signInErrors = [PVRClientError.invalidResponse]
        session.resume(client: client)
        try await waitUntil { client.signIns >= 2 }
        #expect(client.signIns == 2)
    }
}
