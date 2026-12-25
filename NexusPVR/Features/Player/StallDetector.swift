//
//  StallDetector.swift
//  PVR Client
//
//  Tells a playback that waits for data from one that moves
//

import Foundation

/// Fed twice a second or so with the player's position.
nonisolated struct StallDetector: Equatable {
    private var lastPosition: Double = -1
    private var stalls = 0
    private(set) var isStalled = false

    /// Pass nil while standing still is expected, such as when paused.
    mutating func update(position: Double?) {
        guard let position else {
            stalls = 0
            isStalled = false
            return
        }
        // Moving, or jumped back (after a reload).
        if position > lastPosition + 0.1 || position < lastPosition - 1 {
            lastPosition = position
            stalls = 0
        } else {
            stalls += 1
        }
        isStalled = stalls >= 3 || (isStalled && stalls > 0)
    }
}
