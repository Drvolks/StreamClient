//
//  SettingsNavigation.swift
//  PVR Client
//
//  Where the user is in Settings, and what covers it
//

import Foundation

struct SettingsNavigation {
    /// The open category; nil shows the index.
    var category: SettingsCategory?
    var showsEventLog = false
    /// The choices of one setting (Apple TV).
    var popup: SettingsPopup?

    /// Closes what is on top; false when only the index is left.
    @discardableResult
    mutating func goBack() -> Bool {
        if popup != nil {
            popup = nil
        } else if showsEventLog {
            showsEventLog = false
        } else if category != nil {
            category = nil
        } else {
            return false
        }
        return true
    }
}
