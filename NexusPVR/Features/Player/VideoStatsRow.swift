//
//  VideoStatsRow.swift
//  nextpvr-apple-client
//
//  One line of the player's Video panel.
//

import Foundation

nonisolated struct VideoStatsRow: Equatable, Identifiable, Sendable {
    let label: String
    let value: String
    /// Points at a likely cause of choppy playback.
    let isWarning: Bool

    var id: String { label }

    init(_ label: String, _ value: String, isWarning: Bool = false) {
        self.label = label
        self.value = value
        self.isWarning = isWarning
    }
}
