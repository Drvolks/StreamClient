//
//  GuideSearchViewModelTests.swift
//  NexusPVRTests
//
//  The guide's search field, and the pages its results open
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct GuideSearchViewModelTests {
    private func makeCache() -> EPGCache {
        let cache = EPGCache()
        let news = ChannelGroup(name: "News")
        cache.channels = [Channel(id: 1, name: "News One", number: 1, groupIds: [news.id]), Channel(id: 2, name: "Two", number: 2)]
        cache.guideSidebarChannels = cache.channels
        cache.channelGroups = [news]
        cache.merge([
            1: [.fixture(id: 1, name: "Late News", start: .now)],
            2: [.fixture(id: 2, name: "News at Noon", start: .now, channelId: 2)]
        ])
        return cache
    }

    @Test("Counts what matches, then forgets it when the text is cleared")
    func counts() async throws {
        let model = GuideSearchViewModel()
        let cache = makeCache()
        model.text = "news"
        model.search(in: cache, after: .zero)
        try await waitUntil { model.showsResults }
        #expect(model.channelCount == 1)
        #expect(model.programCount == 2)
        #expect(model.groups.map(\.name) == ["News"])

        model.text = "n"
        model.search(in: cache, after: .zero)
        #expect(!model.showsResults)
        #expect(model.channelCount == 0 && model.programCount == 0 && model.groups.isEmpty)
    }

    @Test("Each result opens its page with the search")
    func openResults() {
        let model = GuideSearchViewModel()
        let state = AppState()
        model.text = "news"

        model.openPrograms(in: state)
        #expect(state.selectedTab == .search)
        #expect(state.searchQuery == "news")
        model.openChannels(in: state)
        #expect(state.selectedTab == .guide)
        #expect(state.guideChannelFilter == "news")
        model.open(ChannelGroup(id: 4, name: "News"), in: state)
        #expect(state.guideGroupFilter == 4)
        #expect(state.guideChannelFilter.isEmpty)
        model.clear(in: state)
        #expect(state.guideGroupFilter == nil)
        #expect(model.text.isEmpty)
    }

    @Test("Return needs two letters")
    func submit() {
        let model = GuideSearchViewModel()
        let state = AppState()
        model.text = "n"
        #expect(!model.submit(in: state))
        model.text = "ne"
        #expect(model.submit(in: state))
        #expect(state.searchQuery == "ne")
        #expect(state.selectedTab == .search)
    }
}
