//
//  Date+AirTime.swift
//  PVR Client
//
//  When something aired, for lists
//

import Foundation

extension Date {
    private static let airTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    /// "Oct 15, 2026 · 9:00 PM".
    var airTimeText: String {
        Self.airTimeFormatter.string(from: self).replacingOccurrences(of: " at ", with: " · ")
    }
}
