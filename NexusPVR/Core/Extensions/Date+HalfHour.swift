//
//  Date+HalfHour.swift
//  PVR Client
//
//  The guide moves by half-hours
//

import Foundation

nonisolated extension Date {
    /// The :00 or :30 at or before this time.
    var halfHourStart: Date {
        let calendar = Calendar.current
        return calendar.date(
            bySettingHour: calendar.component(.hour, from: self),
            minute: calendar.component(.minute, from: self) < 30 ? 0 : 30, second: 0, of: self
        ) ?? self
    }
}
