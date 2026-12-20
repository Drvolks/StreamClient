//
//  PlayerDeparture.swift
//  nextpvr-apple-client
//
//  Why a player view goes away.
//

import Foundation

/// What becomes of a playback when its `PlayerView` goes away.
///
/// SwiftUI takes the old view apart after it has built the new one, so by then
/// the player, the live stream and the app state can already be another
/// playback's. Only the view knows what it was playing: this compares that with
/// what is playing now.
nonisolated enum PlayerDeparture: Equatable, Sendable {
    /// The picture-in-picture window goes on without a view.
    case pictureInPicture
    /// Another view has the same playback now (back from picture in picture
    /// before this one was gone, or a second window).
    case takenOver
    /// Something else was opened, and has the screen.
    case replaced
    case closed

    /// - Parameters:
    ///   - playback: what the departing view was playing.
    ///   - shown: what the app shows in the player, nil when it is closed.
    ///   - running: what the session's player is playing, if anything.
    ///   - isOwner: whether that player still belongs to the departing view.
    static func resolve(
        playback: PlaybackID,
        shown: PlaybackID?,
        running: PlaybackID?,
        isOwner: Bool,
        isPiPActive: Bool
    ) -> PlayerDeparture {
        if running == playback {
            if !isOwner { return .takenOver }
            if isPiPActive { return .pictureInPicture }
        }
        if let shown, shown != playback { return .replaced }
        return .closed
    }
}
