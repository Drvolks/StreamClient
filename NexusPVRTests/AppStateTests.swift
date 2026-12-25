//
//  AppStateTests.swift
//  NexusPVRTests
//
//  The sidebar's badges, and the recordings page it opens
//

import Combine
import Testing
import Foundation
@testable import NextPVR

@MainActor
struct AppStateTests {
    @Test("A new state has no search, no player and completed recordings")
    func initialState() {
        let state = AppState()
        #expect(state.searchQuery.isEmpty)
        #expect(!state.isShowingPlayer)
        #expect(state.recordingsFilter == .completed)
        #expect(state.userLevel == 10)
    }

    @Test("The recordings badge shows while something records", arguments: [(0, false), (3, true)])
    func recordingsHasActive(count: Int, expected: Bool) {
        let state = AppState()
        state.activeRecordingCount = count
        #expect(state.recordingsHasActive == expected)
    }

    @Test("A series is selected once it has a name", arguments: [("", false), ("Breaking Bad", true)])
    func hasSelectedSeries(name: String, expected: Bool) {
        let state = AppState()
        state.selectedRecordingsSeriesName = name
        #expect(state.hasSelectedRecordingsSeries == expected)
    }

    // MARK: - setRecordingsFilter

    @Test("setRecordingsFilter changes filter and clears series selection")
    func setRecordingsFilter() {
        let state = AppState()
        state.selectedRecordingsSeriesName = "Series"
        state.showingRecordingsSeriesList = true

        state.setRecordingsFilter(.scheduled, userInitiated: true)

        #expect(state.recordingsFilter == .scheduled)
        #expect(state.selectedRecordingsSeriesName.isEmpty)
        #expect(state.showingRecordingsSeriesList == false)
        #expect(state.recordingsFilterUserOverride == true)
    }

    @Test("setRecordingsFilter userInitiated false does not set override")
    func setRecordingsFilterNotUserInitiated() {
        let state = AppState()
        state.setRecordingsFilter(.recording, userInitiated: false)
        #expect(state.recordingsFilter == .recording)
        #expect(state.recordingsFilterUserOverride == false)
    }

    // MARK: - selectRecordingsSeries

    @Test("selectRecordingsSeries sets name and updates state")
    func selectRecordingsSeries() {
        let state = AppState()
        state.showingRecordingsSeriesList = true

        state.selectRecordingsSeries(named: "Test Series", userInitiated: true)

        #expect(state.selectedRecordingsSeriesName == "Test Series")
        #expect(state.showingRecordingsSeriesList == false)
        #expect(state.recordingsFilterUserOverride == true)
    }

    @Test("selectRecordingsSeries userInitiated false does not set override")
    func selectRecordingsSeriesNotUserInitiated() {
        let state = AppState()
        state.selectRecordingsSeries(named: "Test", userInitiated: false)
        #expect(state.recordingsFilterUserOverride == false)
    }

    // MARK: - showRecordingsSeriesMenu

    @Test("showRecordingsSeriesMenu shows list and clears selection")
    func showRecordingsSeriesMenu() {
        let state = AppState()
        state.selectedRecordingsSeriesName = "Old"

        state.showRecordingsSeriesMenu(userInitiated: true)

        #expect(state.selectedRecordingsSeriesName.isEmpty)
        #expect(state.showingRecordingsSeriesList == true)
        #expect(state.recordingsFilterUserOverride == true)
    }

    @Test("setRecordingsFilter changes between all filter options")
    func setAllFilters() {
        let state = AppState()
        let filters: [RecordingsFilter] = [.completed, .recording, .scheduled]

        for filter in filters {
            state.setRecordingsFilter(filter, userInitiated: true)
            #expect(state.recordingsFilter == filter)
        }
    }

    @Test("Preferences changed elsewhere are taken over, publishing only real changes")
    func adoptPreferences() {
        let state = AppState()
        var preferences = UserPreferences()
        preferences.theme = .dark
        preferences.hideRecordings = true
        preferences.keywords = ["Hockey"]
        state.adopt(preferences)
        #expect(state.theme == .dark)
        #expect(state.hideRecordings)
        #expect(state.topicKeywords == ["Hockey"])

        var changes = 0
        let observer = state.objectWillChange.sink { changes += 1 }
        state.adopt(preferences)
        #expect(changes == 0)
        observer.cancel()
    }
}
