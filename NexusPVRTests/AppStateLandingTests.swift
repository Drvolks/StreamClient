//
//  AppStateLandingTests.swift
//  NexusPVRTests
//
//  Which page the app opens on, and hiding the recordings (#110)
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct AppStateLandingTests {
    /// Opens on `page`, whatever is saved in the test process's settings.
    private func makeState(landingOn page: LandingTabOption = .guide) -> AppState {
        AppState.testLandingTabOverride = page
        defer { AppState.testLandingTabOverride = nil }
        let state = AppState()
        state.hideRecordings = false
        return state
    }

    @Test("The app opens on the landing page", arguments: [
        (LandingTabOption.guide, Tab.guide), (.channels, .channels), (.completedRecordings, .recordings)
    ])
    func initialTab(page: LandingTabOption, tab: Tab) {
        #expect(makeState(landingOn: page).selectedTab == tab)
        #expect(AppState.tab(for: page) == tab)
    }

    @Test("Completed recordings need access to recordings, the guide and channels nothing", arguments: [0, 1, 10], [false, true])
    func availability(level: Int, hidesRecordings: Bool) {
        func isAvailable(_ page: LandingTabOption) -> Bool {
            AppState.isLandingOptionAvailable(page, forUserLevel: level, hideRecordings: hidesRecordings)
        }
        #expect(isAvailable(.guide) && isAvailable(.channels))
        #expect(isAvailable(.completedRecordings) == (level >= 1 && !hidesRecordings))
    }

    @Test("Hiding recordings hides their pages and actions")
    func hideRecordings() {
        let state = makeState()
        #expect(state.showsRecordings)
        #expect(state.canManageRecordings)
        state.hideRecordings = true
        #expect(!state.showsRecordings)
        #expect(!state.canManageRecordings)
    }

    @Test("Hiding recordings leaves their page for the guide, and the others alone", arguments: [
        (Tab.recordings, Tab.guide), (.channels, .channels)
    ])
    func hideRecordingsRedirects(tab: Tab, expected: Tab) {
        let state = makeState()
        state.selectedTab = tab
        state.hideRecordings = true
        #expect(state.selectedTab == expected)
    }

    @Test("The guide stands in for a landing page that is hidden")
    func landingTabFallsBackToGuide() {
        let state = AppState()
        state.hideRecordings = false
        #expect(state.landingTab(for: .completedRecordings) == .completedRecordings)
        state.hideRecordings = true
        #expect(state.landingTab(for: .completedRecordings) == .guide)
        #expect(state.landingTab(for: .channels) == .channels)
    }
}
