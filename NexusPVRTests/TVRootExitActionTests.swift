//
//  TVRootExitActionTests.swift
//  NexusPVRTests
//
//  Tests for the tvOS root Back-button decision (#155).
//

import Testing
@testable import NextPVR

@MainActor
struct TVRootExitActionTests {
    private let popup = SettingsPopup(title: "Theme", options: [])

    @Test("Back with sidebar focused hands the press to the system")
    func sidebarFocusedExitsApp() {
        for tab in [Tab.guide, .channels, .recordings, .topics, .search, .settings] {
            #expect(TVRootExitAction.resolve(selectedTab: tab, sidebarHasFocus: true) == .exitToSystem)
        }
    }

    @Test("Back from content moves focus to the sidebar")
    func contentFocusedGoesToSidebar() {
        for tab in [Tab.guide, .channels, .recordings, .topics, .search, .settings] {
            #expect(TVRootExitAction.resolve(selectedTab: tab, sidebarHasFocus: false) == .focusSidebar)
        }
    }

    @Test("What covers Settings closes before leaving the app")
    func settingsOverlaysAreDismissed() {
        for settings in [SettingsNavigation(popup: popup), SettingsNavigation(showsEventLog: true)] {
            for sidebarHasFocus in [true, false] {
                #expect(TVRootExitAction.resolve(
                    selectedTab: .settings, sidebarHasFocus: sidebarHasFocus, settings: settings
                ) == .goBackInSettings)
            }
        }
    }

    @Test("Back from a Settings category page returns to the index, except from the sidebar")
    func settingsCategoryClosesToIndex() {
        let settings = SettingsNavigation(category: .guide)
        #expect(TVRootExitAction.resolve(selectedTab: .settings, sidebarHasFocus: false, settings: settings) == .goBackInSettings)
        #expect(TVRootExitAction.resolve(selectedTab: .settings, sidebarHasFocus: true, settings: settings) == .exitToSystem)
    }

    @Test("Other tabs ignore the Settings state")
    func settingsStateOnlyInSettings() {
        let settings = SettingsNavigation(category: .guide, showsEventLog: true, popup: popup)
        #expect(TVRootExitAction.resolve(selectedTab: .guide, sidebarHasFocus: false, settings: settings) == .focusSidebar)
    }

    @Test("Going back closes the popup, then the event log, then the category")
    func goBackOrder() {
        var settings = SettingsNavigation(category: .guide, showsEventLog: true, popup: popup)
        settings.goBack()
        #expect(settings.popup == nil && settings.showsEventLog)
        settings.goBack()
        #expect(!settings.showsEventLog && settings.category == .guide)
        settings.goBack()
        #expect(settings.category == nil)
        let closedSomething = settings.goBack()
        #expect(!closedSomething)
    }
}
