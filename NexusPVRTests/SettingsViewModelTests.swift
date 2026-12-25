//
//  SettingsViewModelTests.swift
//  PVR Client
//
//  Editing the preferences from Settings. The demo store keeps the edits in
//  memory; every test is synchronous, so no other one sees it.
//

import Foundation
import Testing

@testable import NextPVR

@MainActor
@Suite(.serialized)
struct SettingsViewModelTests {
    private let appState = AppState()

    /// Runs with preferences kept in memory.
    private func withDemoStore(_ preferences: UserPreferences = UserPreferences(), _ body: (SettingsViewModel) -> Void) {
        UserPreferences.demoStore = preferences
        defer { UserPreferences.demoStore = nil }
        body(SettingsViewModel())
    }

    @Test("Setting a preference saves it and tells the app")
    func setSaves() {
        withDemoStore { model in
            var notifications = 0
            let observer = NotificationCenter.default.addObserver(
                forName: .preferencesDidSync, object: nil, queue: nil
            ) { _ in MainActor.assumeIsolated { notifications += 1 } }
            defer { NotificationCenter.default.removeObserver(observer) }

            model.theme = .dark
            #expect(model.theme == .dark)
            #expect(UserPreferences.load().theme == .dark)
            model.theme = .dark
            #expect(notifications == 1)
        }
    }

    @Test("Setting a preference keeps what was saved elsewhere meanwhile")
    func setKeepsOtherChanges() {
        withDemoStore { model in
            UserPreferences.demoStore?.seekForwardSeconds = 60
            model.seekBackwardSeconds = 5
            #expect(UserPreferences.load().seekForwardSeconds == 60)
            #expect(model.seekForwardSeconds == 60)
        }
    }

    @Test("Reloading picks up a change made elsewhere")
    func reload() {
        withDemoStore { model in
            UserPreferences.demoStore?.hideRecordings = true
            #expect(!model.hideRecordings)
            model.reload()
            #expect(model.hideRecordings)
        }
    }

    @Test("Hiding the groups stops filtering by one")
    func hidingGroupsClearsTheFilter() {
        withDemoStore { model in
            model.showInSidebar(.group, true, appState: appState)
            appState.guideGroupFilter = 3
            appState.guideProfileFilter = 9
            appState.guideChannelFilter = "news"
            model.showInSidebar(.group, false, appState: appState)
            #expect(!model.guideShowGroupsInSidebar)
            #expect(appState.guideGroupFilter == nil)
            #expect(appState.guideProfileFilter == 9)
            #expect(appState.guideChannelFilter.isEmpty)
        }
    }

    @Test("Unticking a group stops filtering by it, unless none is left ticked")
    func togglingGroups() {
        withDemoStore { model in
            model.toggleInSidebar(.group, 1, appState: appState)
            model.toggleInSidebar(.group, 2, appState: appState)
            #expect(model.guideGroupIds == [1, 2])

            appState.guideGroupFilter = 1
            model.toggleInSidebar(.group, 1, appState: appState)
            #expect(model.guideGroupIds == [2])
            #expect(appState.guideGroupFilter == nil)

            // With nothing ticked every group is listed, this one included.
            appState.guideGroupFilter = 2
            model.toggleInSidebar(.group, 2, appState: appState)
            #expect(model.guideGroupIds.isEmpty)
            #expect(appState.guideGroupFilter == 2)
        }
    }

    @Test("Topics are trimmed, added once, moved and removed")
    func topics() {
        withDemoStore { model in
            for topic in ["  Cycling ", "Tennis", "cycling", "   "] {
                model.newTopic = topic
                model.addTopic()
                #expect(model.newTopic.isEmpty)
            }
            #expect(model.keywords == ["Cycling", "Tennis"])
            model.moveTopic("Tennis", by: -1)
            #expect(model.keywords == ["Tennis", "Cycling"])
            model.moveTopic("Tennis", by: -1)
            #expect(model.keywords == ["Tennis", "Cycling"])
            model.removeTopic("Tennis")
            #expect(model.keywords == ["Cycling"])
        }
    }

    @Test("Each category sums up its settings")
    func summaries() {
        var preferences = UserPreferences()
        preferences.landingTab = .channels
        preferences.theme = .light
        preferences.subtitleBackground = false
        preferences.verifyRecordingDurations = true
        preferences.guideShowGroupsInSidebar = true
        preferences.guideGroupIds = [404]
        withDemoStore(preferences) { model in
            let client = PVRClient()
            let epgCache = EPGCache()
            @MainActor func summary(_ category: SettingsCategory) -> String {
                model.summary(of: category, client: client, appState: appState, epgCache: epgCache)
            }
            #expect(summary(.general) == "Channels · Light")
            #expect(summary(.playback) == "Original · 10s / 30s")
            #expect(summary(.subtitles) == "Manual · Medium · no background")
            // The ticked group no longer exists.
            #expect(summary(.guide) == "0 groups")
            #expect(summary(.topics) == "None")
            #expect(summary(.recordings) == "Shown · Durations verified")
            #expect(summary(.advanced) == "Deinterlacing: Automatic")
            model.hideRecordings = true
            #expect(summary(.recordings) == "Hidden")
            model.guideShowGroupsInSidebar = false
            #expect(summary(.guide) == "Groups off")
        }
    }

    @Test("Playback's hint explains the selected quality")
    func hints() {
        withDemoStore { model in
            let client = PVRClient()
            #expect(model.hint(for: .guide, client: client) == SettingsCategory.guide.hint)
            model.streamQuality = .p480
            #expect(model.hint(for: .playback, client: client).hasPrefix(StreamQuality.p480.summary))
        }
    }

    @Test("A custom host that can't work isn't applied")
    func invalidCustomHost() {
        let client = PVRClient()
        let before = client.config
        let model = CustomHostViewModel()
        model.load(from: client.config)
        model.host = "pvr example.com"
        model.apply(to: client)
        #expect(model.error != nil)
        #expect(client.config == before)
    }
}
