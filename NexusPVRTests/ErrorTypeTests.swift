//
//  ErrorTypeTests.swift
//  NexusPVRTests
//
//  Tests for PVRClientError and PVRClientError LocalizedError conformance.
//

import Testing
import Foundation
@testable import NextPVR

struct ErrorTypeTests {

    @Test("PVRClientError networkError with DecodingError suggests URL is incorrect")
    func nextDecodingErrorHint() {
        struct DummyKey: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init?(intValue: Int) { nil }
            init?(stringValue: String) { self.stringValue = stringValue }
        }
        let decodingError = DecodingError.keyNotFound(
            DummyKey(stringValue: "x")!,
            DecodingError.Context(codingPath: [], debugDescription: "missing")
        )
        let err = PVRClientError.networkError(decodingError)
        let desc = err.errorDescription ?? ""
        #expect(desc.lowercased().contains("server url"))
    }

    @Test("PVRClientError notConfigured has expected message")
    func clientNotConfigured() {
        #expect(PVRClientError.notConfigured.errorDescription == "Server not configured")
    }

    @Test("PVRClientError authenticationFailed mentions the PIN on NextPVR")
    func clientAuthFailed() {
        #expect(PVRClientError.authenticationFailed.errorDescription == "Authentication failed. Check your PIN.")
    }

    @Test("PVRClientError apiError returns wrapped message")
    func clientApiError() {
        #expect(PVRClientError.apiError("boom").errorDescription == "boom")
    }

    @Test("PVRClientError invalidResponse has expected message")
    func clientInvalidResponse() {
        #expect(PVRClientError.invalidResponse.errorDescription == "Invalid response from server")
    }

    @Test("PVRClientError sessionExpired mentions reconnect")
    func clientSessionExpired() {
        let desc = PVRClientError.sessionExpired.errorDescription ?? ""
        #expect(desc.lowercased().contains("reconnect"))
    }

    @Test("PVRClientError networkError wraps underlying localizedDescription")
    func clientNetworkError() {
        let url = URLError(.timedOut)
        let err = PVRClientError.networkError(url)
        let desc = err.errorDescription ?? ""
        #expect(desc.hasPrefix("Network error:"))
    }
}
