//
//  PlaybackSessionUpdate.swift
//  PVR Client
//
//  A change to a playback session, sent from the player to the Event Log.
//

import Foundation

/// A change to one `PlaybackSession`, sent by `MPVPlayerCore` (any thread)
/// to `NetworkEventLogging.logPlayback(_:)`.
nonisolated struct PlaybackSessionUpdate: Sendable, Equatable {
    let sessionId: UUID
    var timestamp = Date()
    let kind: PlaybackSessionUpdateKind
}
