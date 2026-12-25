//
//  PlaybackLogLine.swift
//  PVR Client
//
//  One line in a playback session log.
//

import Foundation

/// One line in a `PlaybackSession`. Identical consecutive lines are folded
/// into one with a `repeatCount`, so a stream that repeats the same warning
/// doesn't push the start of the session out of the log.
nonisolated struct PlaybackLogLine: Identifiable, Sendable, Equatable {
    var id = UUID()
    let timestamp: Date
    let level: PlaybackLogLevel
    let text: String
    var repeatCount = 1
}
