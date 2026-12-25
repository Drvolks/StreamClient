//
//  AppTheme.swift
//  PVR Client
//
//  Appearance override (#108)
//

import SwiftUI

nonisolated enum AppTheme: String, CaseIterable, Codable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var label: String { rawValue }

    /// The colour scheme to force on the app; nil follows the device.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    #if os(macOS)
    /// Applied along with `colorScheme` so window chrome and menus match too.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
    #endif
}
