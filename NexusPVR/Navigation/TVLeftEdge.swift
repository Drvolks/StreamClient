//
//  TVLeftEdge.swift
//  PVR Client
//
//  Tells a left press that had nowhere to go from one that moved the focus.
//
//  Focus updates, and the onChange that follows, happen before .onMoveCommand
//  runs. So when the focused item is still the one the last command left there,
//  the press did not move it: nothing sits to its left.
//

import SwiftUI

#if os(tvOS)
nonisolated struct TVLeftEdge<ID: Equatable> {
    private var lastFocused: ID?

    /// Call it for every move command.
    mutating func isLeaving(_ direction: MoveCommandDirection, focused: ID?) -> Bool {
        defer { lastFocused = focused }
        return direction == .left && focused == lastFocused
    }

    /// Call it whenever the focus changes.
    mutating func focusChanged() {
        lastFocused = nil
    }
}
#endif
