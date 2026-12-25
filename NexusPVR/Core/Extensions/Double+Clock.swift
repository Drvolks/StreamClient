//
//  Double+Clock.swift
//  PVR Client
//
//  Positions and durations as a clock shows them
//

import Foundation

nonisolated extension Double {
    /// "1:05:09" or "5:09"; "0:00" for anything a clock can't show.
    var clockText: String {
        guard isFinite, self >= 0 else { return "0:00" }
        let seconds = Int(self)
        let hours = seconds / 3600
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
