//
//  AppState+Landing.swift
//  nextpvr-apple-client
//
//  Which page the app opens on, and which pages this user may open
//

import Foundation

extension AppState {
    /// Resolve the initial landing tab. Honors `testLandingTabOverride` if
    /// set (used by tests for deterministic behavior), otherwise falls back
    /// to the persisted `UserPreferences` value. Unknown / future raw
    /// values fall back to `.guide` so the app still launches cleanly
    /// after a downgrade or corrupted preference blob.
    static func initialLandingTab() -> Tab {
        if let override = testLandingTabOverride {
            return tab(for: override)
        }
        // `--demo-mode --demo-tab Settings` opens any page, for screenshots
        // and UI tests (values are Tab raw values).
        if let tab = demoArgument("--demo-tab").flatMap(Tab.init) { return tab }
        let prefs = UserPreferences.load()
        if prefs.hideRecordings && prefs.landingTab == .completedRecordings {
            return .guide
        }
        return tab(for: prefs.landingTab)
    }

    #if DISPATCHERPVR
    /// The half of the On Demand library a landing option opens; nil for
    /// every other landing (#192).
    static func vodKind(for option: LandingTabOption) -> VODKind? {
        switch option {
        case .vodMovies: return .movies
        case .vodSeries: return .series
        default: return nil
        }
    }

    /// The On Demand index to start on: the landing page's when it is one,
    /// Movies otherwise. The counts aren't known yet at launch, so
    /// `applyVODCounts` corrects this once the server has answered.
    static func initialVODKind() -> VODKind {
        let option = testLandingTabOverride ?? UserPreferences.load().landingTab
        return vodKind(for: option) ?? .movies
    }
    #endif

    /// Map a `LandingTabOption` to the corresponding `Tab`.
    /// The mapping is one-way and centralized so that preferences can be
    /// applied consistently across all platforms and launch paths.
    static func tab(for option: LandingTabOption) -> Tab {
        switch option {
        case .guide: return .guide
        case .channels: return .channels
        case .completedRecordings: return .recordings
        #if DISPATCHERPVR
        #if os(tvOS)
        // Picked on another device: tvOS has no Status page.
        case .stats: return .guide
        #else
        case .stats: return .stats
        #endif
        case .vodMovies, .vodSeries: return .vod
        #endif
        }
    }

    /// Whether a landing option's target tab is available to the current
    /// user. The Completed Recordings landing requires `userLevel >= 1`
    /// (recordings access) and the Status landing (Dispatcharr only)
    /// requires `userLevel >= 1`; an On Demand landing requires the server
    /// to have titles of that kind (`vodCounts`); the other landings are
    /// always available.
    static func isLandingOptionAvailable(
        _ option: LandingTabOption,
        forUserLevel userLevel: Int,
        hideRecordings: Bool = false,
        vodCounts: VODCounts = .none
    ) -> Bool {
        switch option {
        case .guide, .channels:
            return true
        case .completedRecordings:
            return userLevel >= 1 && !hideRecordings
        #if DISPATCHERPVR
        case .stats:
            #if os(tvOS)
            return false
            #else
            return userLevel >= 1
            #endif
        case .vodMovies:
            return vodCounts.movies > 0
        case .vodSeries:
            return vodCounts.series > 0
        #endif
        }
    }

    /// The landing pages this user can pick.
    var landingOptions: [LandingTabOption] {
        #if DISPATCHERPVR
        let counts = vodCounts
        #else
        let counts = VODCounts.none
        #endif
        return LandingTabOption.allCases.filter {
            Self.isLandingOptionAvailable($0, forUserLevel: userLevel, hideRecordings: hideRecordings, vodCounts: counts)
        }
    }

    /// The guide stands in for a saved landing page that can't be opened.
    func landingTab(for saved: LandingTabOption) -> LandingTabOption {
        landingOptions.contains(saved) ? saved : .guide
    }

    /// Keep the selected tab in sync with the user's current access level.
    /// Dispatcharr resolves `userLevel` after launch, so a persisted landing
    /// tab can briefly select Recordings before the app learns the current
    /// user is a Streamer. Redirect in that case so the UI never stays on a
    /// tab that the sidebars have hidden.
    func reconcileSelectedTabForCurrentAccess() {
        if selectedTab == .recordings && !showsRecordings {
            selectedTab = .guide
        }
        #if DISPATCHERPVR && !os(tvOS)
        if selectedTab == .stats && userLevel < 1 {
            selectedTab = .guide
        }
        #endif
    }
}
