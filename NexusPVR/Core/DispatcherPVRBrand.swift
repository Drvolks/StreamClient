//
//  DispatcherPVRBrand.swift
//  DispatcherPVR
//
//  Brand configuration for DispatcherPVR
//

import SwiftUI

nonisolated enum DispatcherPVRBrand: BrandConfig {
    // App identity
    static let appName = "Dispatcharr Client"
    static let serverName = "Dispatcharr"
    static let deviceName = "Dispatcharr-Apple"

    // Network defaults
    static let defaultPort = 9191
    static let defaultPIN = ""
    static let authType: AuthType = .usernamePassword

    // User-facing strings
    static let serverFooter = "Enter your Dispatcharr server address. Default port is 9191."
    static let authFooter = "Enter your Dispatcharr credentials or API key."
    static let configureServerMessage = "Configure your Dispatcharr server in Settings"

    // Colors — blue-teal palette derived from app icon (#438fa4)
    static let success = Color(light: Color(hex: "#2d8a68"), dark: Color(hex: "#3da882"))
    static let warning = Color(light: Color(hex: "#c4872e"), dark: Color(hex: "#e5a03a"))
    static let error = Color(light: Color(hex: "#c43535"), dark: Color(hex: "#d94848"))
    static let recording = Color(light: Color(hex: "#c43535"), dark: Color(hex: "#d94848"))
    static let guideNowPlaying = Color(light: Color(hex: "#d4e7ec"), dark: Color(hex: "#1a3036"))
}
