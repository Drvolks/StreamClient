//
//  CalendarMode.swift
//  PVR Client
//
//  What the calendar shows at a time
//

import Foundation

nonisolated enum CalendarMode: String, CaseIterable {
    case day = "Day"
    case week = "Week"

    var unit: Calendar.Component { self == .day ? .day : .weekOfYear }
}
