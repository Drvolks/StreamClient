//
//  BrandConfig.swift
//  PVR Client
//
//  Brand configuration protocol and typealias resolution
//

import SwiftUI

nonisolated protocol BrandConfig {
    // App identity
    static var appName: String { get }
    static var serverName: String { get }
    static var deviceName: String { get }

    // Network defaults
    static var defaultPort: Int { get }
    static var defaultPIN: String { get }
    static var authType: AuthType { get }

    // User-facing strings
    static var serverFooter: String { get }
    static var authFooter: String { get }
    static var configureServerMessage: String { get }

    // Colors
    static var success: Color { get }
    static var warning: Color { get }
    static var error: Color { get }
    static var recording: Color { get }
    static var guideNowPlaying: Color { get }
}

// Exactly one brand flag must be defined by the target's
// SWIFT_ACTIVE_COMPILATION_CONDITIONS. Without this guard a missing flag
// silently compiles the *other* brand into the app (see build 366/367).
#if DISPATCHERPVR && NEXTPVR
#error("Both DISPATCHERPVR and NEXTPVR are defined. Exactly one brand flag must be set in SWIFT_ACTIVE_COMPILATION_CONDITIONS.")
#elseif !DISPATCHERPVR && !NEXTPVR
#error("No brand flag defined. Set DISPATCHERPVR or NEXTPVR in this target's SWIFT_ACTIVE_COMPILATION_CONDITIONS for every build configuration.")
#endif

#if DISPATCHERPVR
typealias Brand = DispatcherPVRBrand
#if !TOPSHELF_EXTENSION
typealias PVRClient = DispatcherClient
#endif
#else
typealias Brand = NexusPVRBrand
#if !TOPSHELF_EXTENSION
typealias PVRClient = NextPVRClient
#endif
#endif
