//
//  PlaybackLogItem.swift
//  PVR Client
//
//  A row of a playback session log: a line, or the marker for dropped ones
//

import Foundation

nonisolated enum PlaybackLogItem: Identifiable {
    case line(PlaybackLogLine)
    case omission(Int)

    var id: String {
        switch self {
        case .line(let line): line.id.uuidString
        case .omission: "omission"
        }
    }
}
