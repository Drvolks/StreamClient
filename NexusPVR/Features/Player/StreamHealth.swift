//
//  StreamHealth.swift
//  nextpvr-apple-client
//
//  Counts what goes wrong with the stream itself during playback.
//

import Foundation

/// Damage and interruptions in the stream being played, counted from mpv's
/// events. Only counts once playback has settled: a live stream joined between
/// two keyframes, or a seek, always starts with decoding errors and a
/// buffering pause that mean nothing.
nonisolated struct StreamHealth: Equatable, Sendable {
    /// Messages about damaged or missing data, not frames: one bad frame can
    /// take several.
    private(set) var errorCount = 0
    /// Times playback stopped because the buffer ran empty.
    private(set) var rebufferCount = 0
    /// System uptime when playback last started, nil while it hasn't.
    private var playingSince: TimeInterval?

    /// mpv hands over its log lines and property changes after its events, so
    /// those from before the start still arrive just after it.
    private static let settlingTime: TimeInterval = 1

    mutating func streamOpened() {
        self = StreamHealth()
    }

    mutating func seekStarted() {
        playingSince = nil
    }

    mutating func playbackStarted(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        playingSince = now
    }

    mutating func bufferingStarted(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if hasSettled(at: now) { rebufferCount += 1 }
    }

    mutating func logged(
        level: String, prefix: String, text: String,
        at now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        if hasSettled(at: now), Self.isStreamError(level: level, prefix: prefix, text: text) { errorCount += 1 }
    }

    private func hasSettled(at now: TimeInterval) -> Bool {
        playingSince.map { now - $0 > Self.settlingTime } ?? false
    }

    static func isStreamError(level: String, prefix: String, text: String) -> Bool {
        let isError = level == "error" || level == "fatal"
        guard isError || level == "warn" else { return false }
        switch prefix {
        case "ffmpeg/video":
            return isError
        case "ffmpeg/demuxer":
            return text.localizedCaseInsensitiveContains("corrupt")
        case "cplayer":
            return text.hasPrefix("Invalid video timestamp")
        default:
            return false
        }
    }
}
