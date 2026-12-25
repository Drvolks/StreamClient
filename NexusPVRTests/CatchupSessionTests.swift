//
//  CatchupSessionTests.swift
//  PVR Client
//
//  What the client reads of a catch-up session. The payload is the one of the
//  pinned comment on issue #119 (Dispatcharr commit 223dff33).
//

import Foundation
import Testing
@testable import NextPVR

struct CatchupSessionTests {
    @Test("A session is read from the server's answer, whatever else it holds")
    func decoding() throws {
        let json = #"""
        {
          "session_id": "opaque-token",
          "playback_url": "/proxy/catchup/00000000-0000-0000-0000-000000000004?session_id=opaque-token",
          "expires_at": 1719837660,
          "channel_uuid": "00000000-0000-0000-0000-000000000004",
          "start": "2026-07-09T14:00:00Z",
          "future_field": { "foo": "bar" }
        }
        """#
        let session = try JSONDecoder().decode(CatchupSession.self, from: Data(json.utf8))
        #expect(session.sessionId == "opaque-token")
        #expect(session.playbackUrl == "/proxy/catchup/00000000-0000-0000-0000-000000000004?session_id=opaque-token")
    }
}
