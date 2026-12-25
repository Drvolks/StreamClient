//
//  NowPlaying.swift
//  PVR Client
//
//  What the player is showing
//

import Foundation

struct NowPlaying: Identifiable {
    let id: PlaybackID
    let url: URL
    let title: String
    /// Set when the player is showing a local downloaded file, so its position
    /// is saved to that item's sidecar rather than to the server.
    var downloadId: UUID?
    var recordingId: Int?
    var resumePosition: Int?
    var channelId: Int?
    var channelName: String?
    var isRecordingInProgress = false
    var recordingStartTime: Date?
    /// Dispatcharr catch-up (timeshift) session id (#119), when the current
    /// stream is archived playback rather than live/recording. Revoked by
    /// `PlayerView` on teardown — see `endCatchupSessionIfNeeded()`.
    var catchupSessionId: String?
    /// The programme the current catch-up session was minted for (#150), so the
    /// player can mint the next session in the chain when the archive runs out
    /// while the programme is still airing.
    var catchupProgram: CatchupProgramContext?
    /// The uuid of the VOD movie or episode being played (#17); nil for
    /// everything else. Its position is saved on the device by `PlayerView`.
    var vodId: String?
}
