//
//  GuideTimeline.swift
//  PVR Client
//
//  The hours the guide shows for a day
//

import Foundation

nonisolated struct GuideTimeline {
    let start: Date
    let hourCount: Int
    /// The day it was made for, and what else it depends on.
    let day: Range<Date>
    private let halfHour: Int
    private let includesPastHours: Bool

    /// Today starts at the current half-hour, or at midnight when the past can
    /// be browsed. Late at night it still shows a few hours.
    init(day date: Date, now: Date = Date(), includesPastHours: Bool = false) {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: date)
        day = midnight..<(calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight.addingTimeInterval(86_400))
        halfHour = Self.halfHour(of: now)
        self.includesPastHours = includesPastHours

        if day.contains(now), !includesPastHours {
            start = now.halfHourStart
            let startsAtHalfHour = calendar.component(.minute, from: now) >= 30
            hourCount = max(24 - calendar.component(.hour, from: now) + (startsAtHalfHour ? 1 : 0), 6)
        } else {
            start = midnight
            hourCount = 24
        }
    }

    /// Cheap, as it is asked for every row (#141).
    func isCurrent(for date: Date, now: Date = Date(), includesPastHours: Bool) -> Bool {
        day.contains(date) && halfHour == Self.halfHour(of: now) && self.includesPastHours == includesPastHours
    }

    private static func halfHour(of date: Date) -> Int {
        Int(date.timeIntervalSince1970 / 1800)
    }
}
