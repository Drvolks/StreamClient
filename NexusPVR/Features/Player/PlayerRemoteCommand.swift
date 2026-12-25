//
//  PlayerRemoteCommand.swift
//  nextpvr-apple-client
//
//  What the Siri Remote asks of the player
//

import Foundation

enum PlayerRemoteCommand: Equatable {
    case playPause
    case select
    case menu
    case up
    case down
    case left
    case right
    /// Skip backward (negative) or forward, by this many seek steps.
    case seek(Int)

    /// Hold-to-scrub acceleration: longer holds take bigger steps.
    static func holdMultiplier(tick: Int) -> Int {
        switch tick {
        case ..<8: 1
        case ..<16: 2
        case ..<28: 4
        default: 8
        }
    }
}
