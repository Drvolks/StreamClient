//
//  CalendarSpan.swift
//  PVR Client
//
//  The day, or the week, that the calendar shows
//

import Foundation

nonisolated struct CalendarSpan: Equatable {
    let mode: CalendarMode
    let date: Date

    var days: [Date] {
        let calendar = Calendar.current
        guard mode == .week, let week = calendar.dateInterval(of: .weekOfYear, for: date) else {
            return [calendar.startOfDay(for: date)]
        }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
    }

    /// "Thu, Oct 8" for a day; "Oct 4 – 10" or "Sep 28 – Oct 4" for a week.
    var title: String {
        guard mode == .week, let first = days.first, let last = days.last else {
            return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return (first..<last).formatted(.interval.month(.abbreviated).day())
    }

    /// Whether the previous day or week still reaches `earliest`.
    func canGoBack(to earliest: Date) -> Bool {
        guard let first = days.first, let limit = CalendarSpan(mode: mode, date: earliest).days.first else { return false }
        return first > limit
    }

    /// The date that many days or weeks away, `earliest` at the soonest.
    func date(movedBy offset: Int, notBefore earliest: Date) -> Date {
        let moved = Calendar.current.date(byAdding: mode.unit, value: offset, to: date) ?? date
        return max(moved, earliest)
    }

    /// The hour to scroll to: just before now, or before the first program.
    func firstHour(of programs: [Date: [MatchingProgram]], now: Date = Date()) -> Int {
        let calendar = Calendar.current
        let start = days.contains(calendar.startOfDay(for: now))
            ? now : days.flatMap { programs[$0] ?? [] }.map(\.program.startDate).min()
        return start.map { max(0, calendar.component(.hour, from: $0) - 1) } ?? 0
    }
}
