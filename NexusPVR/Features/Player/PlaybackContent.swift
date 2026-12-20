//
//  PlaybackContent.swift
//  nextpvr-apple-client
//
//  What a player is playing.
//

import Foundation

/// What a player is playing, by the id its position is kept under rather than
/// by its address: NextPVR addresses carry a new SID at every opening, demo
/// mode plays one clip for everything, and a live seek or a catch-up
/// continuation changes the address of a playback that goes on.
nonisolated enum PlaybackContent: Hashable, Sendable {
    case download(UUID)
    /// A movie or an episode, by uuid (#17).
    case vod(String)
    case recording(Int)
    /// A programme from the catch-up archive, whichever session plays it.
    case catchup(channelUuid: String, programStart: Date)
    /// nil for a stream that isn't a channel (the debug test stream).
    case live(channelId: Int?)

    /// The same order `PlaybackPositionSaver` goes by: a local file before
    /// anything the server holds.
    init(
        downloadId: UUID? = nil,
        vodId: String? = nil,
        recordingId: Int? = nil,
        catchupProgram: CatchupProgramContext? = nil,
        channelId: Int? = nil
    ) {
        if let downloadId {
            self = .download(downloadId)
        } else if let vodId {
            self = .vod(vodId)
        } else if let recordingId {
            self = .recording(recordingId)
        } else if let catchupProgram {
            self = .catchup(channelUuid: catchupProgram.channelUuid, programStart: catchupProgram.programStart)
        } else {
            self = .live(channelId: channelId)
        }
    }
}
