//
//  MPVPlayerOptions.swift
//  nextpvr-apple-client
//
//  How a stream has to be played
//

import Foundation

nonisolated struct MPVPlayerOptions {
    var isRecordingInProgress = false
    var recordingStartTime: Date?
    /// Raw, unindexed MPEG-TS proxied streams (Dispatcharr catch-up, #119)
    /// don't have a reliable keyframe index the way a properly-muxed
    /// recording does, so the app's default precise (`hr-seek`) seeking
    /// lands mid-GOP and forces the decoder to grind through corrupted
    /// frames until the next real keyframe — several seconds of
    /// "hardware accelerator failed to decode picture" spam. Forcing
    /// keyframe-only seeking for these streams trades a little seek
    /// precision for landing cleanly and immediately.
    var preferKeyframeSeek = false
}
