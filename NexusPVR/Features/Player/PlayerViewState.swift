//
//  PlayerViewState.swift
//  nextpvr-apple-client
//
//  What a player view hands to the next one.
//

import Foundation

/// What `PlayerView` worked out about its playback and mpv can't tell again.
/// `ActivePlayerSession` keeps it while picture in picture plays without a
/// view, so the view that takes the player over goes on from there instead of
/// treating the stream as freshly opened.
nonisolated struct PlayerViewState: Equatable, Sendable {
    /// Where mpv's clock started, for streams that don't start at zero.
    var startTimeOffset: Double = 0
    /// Seconds played by earlier sessions of a catch-up chain (#150).
    var catchupPlayedOffset: Double = 0
    /// The catch-up session feeding the player now.
    var catchupSessionId: String?
    /// Place in the live timeshift buffer (#148).
    var liveTracker = LivePositionTracker()
}
