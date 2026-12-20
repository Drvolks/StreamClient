//
//  PlaybackID.swift
//  nextpvr-apple-client
//
//  Tells one playback from another.
//

import Foundation

/// Identifies a playback. Two equal ids are one playback going on: the player
/// running for it is taken over as it is. A different id needs a new player.
///
/// It is the SwiftUI identity of `PlayerView` as well as what
/// `ActivePlayerSession` knows its player by.
nonisolated struct PlaybackID: Hashable, Sendable {
    let content: PlaybackContent
    /// Where the content was opened, when another address is another stream of
    /// it: a live channel whose previous stream was released to open this one
    /// (NextPVR, Dispatcharr HLS), or another source of a movie. nil for the
    /// rest, whose address may change while the stream behind it doesn't.
    let address: URL?
    /// Goes up when something is played again from its beginning on purpose,
    /// which must not take over the player already running for it.
    let restarts: Int

    init(_ content: PlaybackContent, openedAt url: URL, restarts: Int = 0) {
        self.content = content
        switch content {
        case .live, .vod: address = url
        case .download, .recording, .catchup: address = nil
        }
        self.restarts = restarts
    }

    /// Whether this plays from the beginning what `previous` was playing, in
    /// which case the place `previous` had reached must not be saved over the
    /// fresh start.
    func startsOver(_ previous: PlaybackID) -> Bool {
        content == previous.content && restarts != previous.restarts
    }
}
