//
//  CatchupSession.swift
//  PVR Client
//
//  A playback session on a channel's archive (#119), as Dispatcharr describes it
//

import Foundation

nonisolated struct CatchupSession: Decodable, Equatable, Sendable {
    /// Opens the stream and ends the session: a credential, so never log it.
    let sessionId: String
    /// From the server's root: "/proxy/catchup/abc123?session_id=xyz789".
    let playbackUrl: String

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case playbackUrl = "playback_url"
    }
}
