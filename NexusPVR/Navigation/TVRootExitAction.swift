//
//  TVRootExitAction.swift
//  NexusPVR
//
//  Decides what the tvOS root navigation does with a Siri Remote Back
//  (exit command) press. Kept platform-independent so it can be unit tested
//  from the iOS test target.
//

import Foundation

/// The action the tvOS root navigation takes for one Back press.
enum TVRootExitAction {
    /// Close the topmost thing in Settings: a popup, the event log, or a
    /// category page.
    case goBackInSettings
    /// Move focus from the content area back to the sidebar.
    case focusSidebar
    /// Leave the press unhandled so tvOS returns to the app launcher (#155).
    case exitToSystem

    /// Priority mirrors standard tvOS behaviour: dismiss overlays first, then
    /// step back inside the app, and only when there is nothing left to
    /// dismiss hand the press to the system so a single tap leaves the app.
    static func resolve(
        selectedTab: Tab, sidebarHasFocus: Bool, settings: SettingsNavigation = SettingsNavigation()
    ) -> TVRootExitAction {
        if selectedTab == .settings {
            if settings.popup != nil || settings.showsEventLog { return .goBackInSettings }
            // From the sidebar, Back still leaves the app.
            if settings.category != nil && !sidebarHasFocus { return .goBackInSettings }
        }
        return sidebarHasFocus ? .exitToSystem : .focusSidebar
    }
}
