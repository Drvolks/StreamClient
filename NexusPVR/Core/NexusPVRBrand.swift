//
//  NexusPVRBrand.swift
//  NexusPVR
//
//  Brand configuration for NexusPVR
//

import SwiftUI

nonisolated enum NexusPVRBrand: BrandConfig {
    // App identity
    static let appName = "NextPVR Client"
    static let serverName = "NextPVR"
    static let deviceName = "NextPVR-Apple"

    // Network defaults
    static let defaultPort = 8866
    static let defaultPIN = "0000"
    static let authType: AuthType = .pin

    // User-facing strings
    static let serverFooter = "Enter your NextPVR server address. Default port is 8866."
    static let authFooter = "Enter your NextPVR PIN for authentication."
    static let configureServerMessage = "Configure your NextPVR server in Settings"

    // Colors
    static let success = Color(light: Color(hex: "#34a853"), dark: Color(hex: "#4caf50"))
    static let warning = Color(light: Color(hex: "#e67e00"), dark: Color(hex: "#ff9800"))
    static let error = Color(light: Color(hex: "#d32f2f"), dark: Color(hex: "#f44336"))
    static let recording = Color(light: Color(hex: "#c2185b"), dark: Color(hex: "#e91e63"))
    static let guideNowPlaying = Color(light: Color(hex: "#d0e8ff"), dark: Color(hex: "#1e3a5f"))
}
