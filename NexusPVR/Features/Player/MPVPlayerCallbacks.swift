//
//  MPVPlayerCallbacks.swift
//  nextpvr-apple-client
//
//  What the player reports to the view around it. Always called on the main
//  thread.
//

import Foundation

nonisolated struct MPVPlayerCallbacks {
    var onPositionUpdate: (@MainActor (_ position: Double, _ duration: Double) -> Void)?
    var onPlaybackEnded: (@MainActor () -> Void)?
    /// Called on MPV_EVENT_PLAYBACK_RESTART only, when mpv actually resumes
    /// after a seek or a buffering pause, so it's the reliable signal for e.g.
    /// clearing a "Seeking…" indicator (#119).
    var onPlaybackRestarted: (@MainActor () -> Void)?
    var onVideoInfoUpdate: (@MainActor (MPVVideoInfo) -> Void)?
}
