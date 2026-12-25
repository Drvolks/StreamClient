//
//  PlayerPanelRow.swift
//  nextpvr-apple-client
//
//  Something to choose in the player's panel: a chapter or a track
//

import Foundation

struct PlayerPanelRow: Identifiable {
    /// Position in the panel, which is also what the Siri Remote moves through.
    let id: Int
    let title: String
    var detail = ""
    /// Where a chapter starts, shown on the right.
    var time: Double?
    var icon: String?
    var isSelected = false
    let choose: () -> Void
}
