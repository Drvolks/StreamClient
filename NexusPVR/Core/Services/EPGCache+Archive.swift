//
//  EPGCache+Archive.swift
//  PVR Client
//
//  How far back the catch-up archive goes
//

import Foundation

extension EPGCache {
    var archiveDays: Int {
        channels.filter(\.isCatchup).map(\.catchupDays).max() ?? 0
    }

    /// The first day with archived programs to go back to; today without any.
    var earliestArchiveDay: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let earliestEPGDate, let archiveStart = calendar.date(byAdding: .day, value: -archiveDays, to: today) else {
            return today
        }
        return min(today, max(archiveStart, calendar.startOfDay(for: earliestEPGDate)))
    }
}
