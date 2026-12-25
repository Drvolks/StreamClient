//
//  TabTests.swift
//  NexusPVRTests
//
//  Tests for Tab enum: id, icon, label, sidebar tabs.
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct TabTests {

    @Test("Tab id equals raw value")
    func idEqualsRawValue() {
        #expect(Tab.guide.id == "Guide")
        #expect(Tab.channels.id == "Channels")
        #expect(Tab.recordings.id == "Recordings")
        #expect(Tab.topics.id == "Topics")
        #expect(Tab.calendar.id == "Calendar")
        #expect(Tab.search.id == "Search")
        #expect(Tab.settings.id == "Settings")
    }

    @Test("Tab label equals raw value")
    func labelEqualsRawValue() {
        #expect(Tab.guide.label == "Guide")
        #expect(Tab.channels.label == "Channels")
        #expect(Tab.recordings.label == "Recordings")
        #expect(Tab.settings.label == "Settings")
    }

    @Test("Tab icon returns expected SF Symbol names")
    func iconReturnsExpectedSymbols() {
        #expect(Tab.guide.icon == "calendar")
        #expect(Tab.channels.icon == "tv")
        #expect(Tab.topics.icon == "star.fill")
        #expect(Tab.calendar.icon == "calendar.badge.clock")
        #expect(Tab.search.icon == "magnifyingglass")
        #expect(Tab.recordings.icon == "recordingtape")
        #expect(Tab.settings.icon == "gear")
    }

    @Test("On Demand only exists on Dispatcharr")
    func onDemandPlacement() {
        let cases = Tab.sidebarTabs(userLevel: 10, showsVOD: true)
        #expect(cases == Tab.sidebarTabs(userLevel: 10))
        #expect(cases.allSatisfy { !$0.isVOD })
    }

    @Test("Sidebar tabs follow what the user may see", arguments: [
        (userLevel: 0, hideRecordings: false, showsRecordings: false),
        (userLevel: 1, hideRecordings: false, showsRecordings: true),
        (userLevel: 10, hideRecordings: false, showsRecordings: true),
        (userLevel: 10, hideRecordings: true, showsRecordings: false)
    ])
    func sidebarTabs(userLevel: Int, hideRecordings: Bool, showsRecordings: Bool) {
        let tabs = Tab.sidebarTabs(userLevel: userLevel, hideRecordings: hideRecordings)
        #expect(tabs.prefix(2) == [.guide, .channels])
        #expect(tabs.contains(.recordings) == showsRecordings)
        #expect(tabs.contains(.topics))
        #expect(!tabs.contains(.search))
        #expect(tabs.last == .settings)
        #if os(tvOS)
        #expect(!tabs.contains(.calendar))
        #else
        #expect(tabs.contains(.calendar))
        #expect(tabs.contains(.downloads))
        #endif
    }
}
