//
//  SidebarSectionTests.swift
//  PVR Client
//
//  What the sidebar lists
//

import Testing

@testable import NextPVR

@MainActor
struct SidebarSectionTests {
    private let appState = AppState()
    private let groups = [ChannelFilterOption(name: "News", value: 1), ChannelFilterOption(name: "Sports", value: 2)]

    private func rows(_ tab: Tab, _ preferences: UserPreferences) -> [SidebarRow] {
        SidebarSection.all(appState: appState, preferences: preferences) { $0 == .group ? groups : [] }
            .first { $0.tab == tab }?.rows ?? []
    }

    @Test("Groups are listed when Settings shows them")
    func groupsAreOptional() {
        var preferences = UserPreferences()
        #expect(rows(.guide, preferences).isEmpty)
        preferences.guideShowGroupsInSidebar = true
        #expect(rows(.guide, preferences).map(\.label) == ["News", "Sports"])
        #expect(rows(.channels, preferences).map(\.label) == ["News", "Sports"])
    }

    @Test("Only the ticked groups are listed, once some are")
    func tickedGroups() {
        var preferences = UserPreferences()
        preferences.guideShowGroupsInSidebar = true
        preferences.guideGroupIds = [2]
        #expect(rows(.guide, preferences).map(\.item) == [.channels(.guide, .group, 2)])
    }

    @Test("Opening a group narrows the page to it")
    func openingAGroup() {
        appState.guideProfileFilter = 5
        let item = SidebarItem.channels(.channels, .group, 2)
        item.select(in: appState)
        #expect(appState.selectedTab == .channels)
        #expect(appState.guideGroupFilter == 2)
        #expect(appState.guideProfileFilter == nil)
        #expect(item.isSelected(in: appState))
        #expect(!SidebarItem.allChannels(.channels).isSelected(in: appState))
        #expect(item.accessibilityIdentifier == "channel-group-2")
    }

    @Test("Topics open on their own row, and Manage in Settings")
    func topics() {
        appState.topicKeywords = ["Cycling", "Tennis"]
        #expect(appState.selectedTopicKeyword == "Cycling")
        SidebarItem.topicKeyword("Tennis").select(in: appState)
        #expect(appState.selectedTab == .topics)
        #expect(rows(.topics, UserPreferences()).map(\.label) == ["Cycling", "Tennis"])
        // The selected topic went away.
        appState.topicKeywords = ["Cycling"]
        #expect(appState.selectedTopicKeyword == "Cycling")

        SidebarItem.topicManage.select(in: appState)
        #expect(appState.selectedTab == .settings)
        #expect(appState.settings.category == .topics)
    }
}
