//
//  EPGCacheFilterTests.swift
//  NexusPVRTests
//
//  Channels by search, profile and group, and the groups themselves
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct EPGCacheFilterTests {
    private func makeCache() -> EPGCache {
        let cache = EPGCache()
        cache.channels = [
            Channel(id: 1, name: "ABC News", number: 1, groupId: 10),
            Channel(id: 2, name: "NBC Sports", number: 2, groupId: 10),
            Channel(id: 3, name: "CBS Drama", number: 3, groupId: 20)
        ]
        cache.channelProfiles = [
            ChannelProfile(id: 1, name: "Favorites", channels: [1, 3]), ChannelProfile(id: 2, name: "Empty", channels: [999])
        ]
        return cache
    }

    @Test("Channels match a search by name or number", arguments: [
        ("", [1, 2, 3]), ("abc", [1]), ("NEWS", [1]), ("2", [2]), ("XYZ", [])
    ])
    func search(query: String, expected: [Int]) {
        #expect(makeCache().channels(profile: nil, group: nil, matching: query).map(\.id) == expected)
    }

    @Test("A profile limits the channels, unless it is unknown", arguments: [
        (nil, [1, 2, 3]), (1, [1, 3]), (2, []), (99, [1, 2, 3])
    ] as [(Int?, [Int])])
    func profile(id: Int?, expected: [Int]) {
        #expect(makeCache().channels(profile: id, group: nil).map(\.id) == expected)
    }

    @Test("A group limits the channels", arguments: [(nil, [1, 2, 3]), (10, [1, 2]), (99, [])] as [(Int?, [Int])])
    func group(id: Int?, expected: [Int]) {
        #expect(makeCache().channels(profile: nil, group: id).map(\.id) == expected)
    }

    @Test("Group filter matches multi-group membership")
    func channelsInGroupMatchesGroupIds() {
        let cache = EPGCache()
        cache.channels = [
            Channel(id: 1, name: "A", number: 1, groupIds: [30, 40]),
            Channel(id: 2, name: "B", number: 2, groupIds: [40]),
            Channel(id: 3, name: "C", number: 3)
        ]
        #expect(cache.channels(profile: nil, group: 30).map(\.id) == [1])
        #expect(cache.channels(profile: nil, group: 40).map(\.id) == [1, 2])
        #expect(cache.channels(profile: nil, group: 50).isEmpty)
        #expect(cache.channels(profile: nil, group: nil).count == 3)
    }

    // MARK: - Group search (sidebar dropdown, #158)

    private var searchGroups: [ChannelGroup] {
        [ChannelGroup(name: "Sports"), ChannelGroup(name: "Sports Extra"), ChannelGroup(name: "News"), ChannelGroup(name: "Empty")]
    }

    private var searchChannels: [Channel] {
        [
            Channel(id: 1, name: "A", number: 1, groupIds: [ChannelGroup.stableId(forName: "Sports")]),
            Channel(id: 2, name: "B", number: 2, groupIds: [ChannelGroup.stableId(forName: "Sports Extra")]),
            Channel(id: 3, name: "C", number: 3, groupIds: [ChannelGroup.stableId(forName: "News")])
        ]
    }

    private func makeCache(_ groups: [ChannelGroup], _ channels: [Channel]) -> EPGCache {
        let cache = EPGCache()
        cache.channelGroups = groups
        cache.guideSidebarChannels = channels
        return cache
    }

    @Test("Only groups with channels are offered, in the server's order")
    func populatedGroups() {
        #expect(makeCache(searchGroups, searchChannels).populatedChannelGroups.map(\.name) == ["Sports", "Sports Extra", "News"])
        #expect(makeCache(searchGroups.reversed(), searchChannels).populatedChannelGroups.map(\.name)
            == ["News", "Sports Extra", "Sports"])
        #expect(makeCache(searchGroups, [Channel(id: 1, name: "A", number: 1)]).populatedChannelGroups.isEmpty)
    }

    @Test("A search finds the groups with channels by name, and none when it is empty", arguments: [
        ("sport", ["Sports", "Sports Extra"]), ("NEWS", ["News"]), ("empty", []), ("", [])
    ])
    func groupSearch(query: String, expected: [String]) {
        #expect(makeCache(searchGroups, searchChannels).channelGroups(matching: query).map(\.name) == expected)
        #expect(makeCache([], searchChannels).channelGroups(matching: query).isEmpty)
    }

    @Test("Dispatcharr's single-group membership counts too")
    func singleGroupMembership() {
        let cache = makeCache([ChannelGroup(id: 10, name: "Movies")], [Channel(id: 1, name: "A", number: 1, groupId: 10)])
        #expect(cache.populatedChannelGroups.map(\.id) == [10])
        #expect(cache.channelGroups(matching: "mov").map(\.id) == [10])
    }

    @Test("Group search on the cache reads the unfiltered sidebar snapshot")
    func groupSearchUsesSidebarSnapshot() {
        let cache = EPGCache()
        // guideSidebarChannels is only populated by a load, so an untouched
        // cache must not surface groups it cannot back with channels.
        cache.channelGroups = searchGroups
        cache.channels = searchChannels
        #expect(cache.channelGroups(matching: "sport").isEmpty)
    }

    // MARK: - Groups reported by the server

    private let sports = ChannelGroup(name: "Sports")
    private let news = ChannelGroup(name: "News")

    private func apply(_ members: [(group: ChannelGroup, channels: [Int])], to cache: EPGCache) {
        let ids = Dictionary(uniqueKeysWithValues: members.map { ($0.group.id, $0.channels) })
        cache.applyChannelGroups(ChannelGroupCatalog(groups: members.map(\.group), channelIdsByGroupId: ids))
    }

    private func makeUngroupedCache() -> EPGCache {
        let cache = EPGCache()
        cache.channels = (1...3).map { Channel(id: $0, name: "Channel \($0)", number: $0) }
        return cache
    }

    @Test("Applying groups stamps their members and keeps every channel")
    func applyGroups() {
        let cache = makeUngroupedCache()
        apply([(sports, [1, 2]), (news, [2])], to: cache)
        #expect(cache.channelGroups.map(\.name) == ["Sports", "News"])
        #expect(cache.channels(profile: nil, group: sports.id).map(\.id) == [1, 2])
        #expect(cache.channels(profile: nil, group: news.id).map(\.id) == [2])
        #expect(cache.channelMap[2]?.groupIds == [sports.id, news.id])
        #expect(cache.channels(profile: nil, group: nil).count == 3)
    }

    @Test("Applying groups again drops the memberships removed on the server")
    func reapplyGroups() {
        let cache = makeUngroupedCache()
        apply([(sports, [1, 2]), (news, [2])], to: cache)
        apply([(sports, [1])], to: cache)
        #expect(cache.channelGroups.map(\.name) == ["Sports"])
        #expect(cache.channels(profile: nil, group: sports.id).map(\.id) == [1])
        #expect(cache.channels(profile: nil, group: news.id).isEmpty)
        #expect(cache.channelMap[2]?.groupIds.isEmpty == true)
    }

    @Test("Without groups every channel is listed; a group without channels matches none")
    func emptyGroups() {
        let cache = makeUngroupedCache()
        apply([], to: cache)
        #expect(cache.channelGroups.isEmpty)
        #expect(cache.channels(profile: nil, group: nil).count == 3)
        #expect(cache.channels.allSatisfy { $0.groupIds.isEmpty })

        apply([(sports, [])], to: cache)
        #expect(cache.channelGroups.count == 1)
        #expect(cache.channels(profile: nil, group: sports.id).isEmpty)
    }
}
