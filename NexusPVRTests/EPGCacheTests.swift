//
//  EPGCacheTests.swift
//  NexusPVRTests
//
//  Loading, refreshing and merging the guide, and finding programs in it
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct EPGCacheTests {

    private func makeChannels() -> [Channel] {
        [
            Channel(id: 1, name: "ABC News", number: 1, groupId: 10),
            Channel(id: 2, name: "NBC Sports", number: 2, groupId: 10),
            Channel(id: 3, name: "CBS Drama", number: 3, groupId: 20)
        ]
    }

    private func makeProgram(id: Int, start: Date) -> Program {
        .fixture(id: id, start: start, channelId: id)
    }

    // MARK: - Invalidation

    @Test("invalidate clears channel state")
    func invalidateClearsEverything() {
        let cache = EPGCache()
        cache.channels = makeChannels()
        cache.channelProfiles = [ChannelProfile(id: 1, name: "Test", channels: [1])]
        cache.channelGroups = [ChannelGroup(id: 1, name: "Sports")]

        cache.invalidate()

        #expect(cache.channels.isEmpty)
        #expect(cache.channelProfiles.isEmpty)
        #expect(cache.channelGroups.isEmpty)
        #expect(cache.hasLoaded == false)
        #expect(cache.isFullyLoaded == false)
    }

    @Test("A load that was invalidated in flight leaves the cache alone (#179)")
    func invalidatedLoadIsDropped() async {
        let cache = EPGCache()
        // Nothing listens on port 1, so the load suspends on its sign-in and
        // then fails — after the invalidate below.
        let unreachable = PVRClient(config: ServerConfig(host: "127.0.0.1", port: 1, pin: "0000", useHTTPS: false))

        let staleLoad = Task { await cache.loadData(using: unreachable) }
        await Task.yield()
        #expect(cache.isLoading)

        cache.invalidate()
        #expect(cache.isLoading == false)
        await staleLoad.value

        // The superseded failure must not mark the cache as loaded.
        #expect(cache.hasLoaded == false)
        #expect(cache.error == nil)

        await cache.loadData(using: PVRClient(config: ServerConfig(host: "demo", pin: "", useHTTPS: false)))
        #expect(cache.hasLoaded)
        #expect(!cache.channels.isEmpty)
        #expect(cache.error == nil)
    }

    // MARK: - EPG generation (#141)

    @Test("epgGeneration starts at zero and advances when the EPG is replaced")
    func epgGenerationAdvancesOnMutation() {
        let cache = EPGCache()
        #expect(cache.epgGeneration == 0)

        // invalidate() reassigns `epg`, which is what consumers key their
        // memoized slices on.
        cache.invalidate()
        #expect(cache.epgGeneration > 0)
    }

    // MARK: - Refresh

    @Test("refresh keeps cached data when the server is not configured")
    func refreshUnconfiguredKeepsData() async {
        let cache = EPGCache()
        cache.channels = makeChannels()

        await cache.refresh(using: PVRClient(config: ServerConfig(host: "", pin: "", useHTTPS: false)))

        // Unlike reloadData (which invalidates first), refresh must never blank
        // the grid — the user keeps seeing the channels they had.
        #expect(cache.channels.count == 3)
        #expect(cache.error != nil)
        #expect(cache.isRefreshing == false)
    }

    // MARK: - Program Access

    @Test("earliestProgramDate finds the oldest EPG entry across channels")
    func earliestProgramDateAcrossChannels() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let oldest = now.addingTimeInterval(-3 * 86_400)
        let listings = [
            1: [makeProgram(id: 1, start: now)],
            2: [makeProgram(id: 2, start: oldest), makeProgram(id: 3, start: now.addingTimeInterval(-86_400))]
        ]

        #expect(listings.earliestStart == oldest)
        #expect(ProgramListings().earliestStart == nil)
    }

    // MARK: - Merging (#157)

    @Test("Merging day listings adds new programs and keeps each channel sorted")
    func mergingAddsAndSorts() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let cached = [1: [makeProgram(id: 10, start: now)]]
        let incoming = [
            1: [makeProgram(id: 12, start: now.addingTimeInterval(7200)), makeProgram(id: 9, start: now.addingTimeInterval(-3600))],
            2: [makeProgram(id: 20, start: now)]
        ]

        let merged = cached.adding(incoming)

        #expect(merged[1]?.map(\.id) == [9, 10, 12])
        #expect(merged[2]?.map(\.id) == [20])
    }

    @Test("A program returned by two adjacent days is kept once")
    func mergingDedupesById() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let spanningMidnight = makeProgram(id: 10, start: now)
        let cached = [1: [spanningMidnight]]
        let incoming = [1: [spanningMidnight, spanningMidnight, makeProgram(id: 11, start: now.addingTimeInterval(3600))]]

        #expect(cached.adding(incoming)[1]?.map(\.id) == [10, 11])
    }

    @Test("Merging nothing, or an empty day, leaves the cache as it was")
    func mergingEmptyKeepsCache() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let cached = [1: [makeProgram(id: 10, start: now)]]

        #expect(cached.adding([:])[1]?.map(\.id) == [10])
        let merged = cached.adding([1: [], 2: []])
        #expect(merged[1]?.map(\.id) == [10])
        #expect(merged[2] == nil)
    }

    @Test("ensureDay reports failure and keeps the cache when the server can't be reached")
    func ensureDayFailureKeepsCache() async {
        let cache = EPGCache()
        cache.channels = makeChannels()
        let client = PVRClient(config: ServerConfig(host: "", pin: "", useHTTPS: false))

        let loaded = await cache.ensureDay(Date(), using: client)

        #expect(loaded == false)
        #expect(cache.channels.count == 3)
        #expect(cache.epg.isEmpty)
    }

    @Test("An empty cache has nothing loaded, and no programs")
    func initialState() {
        let cache = EPGCache()
        #expect(!cache.isLoading && !cache.isRefreshing && !cache.hasLoaded && !cache.isFullyLoaded)
        #expect(cache.channels.isEmpty)
        #expect(cache.channelMap.isEmpty)
        #expect(cache.error == nil)
        #expect(cache.programs(for: 1, on: Date()).isEmpty)
        #expect(cache.currentProgram(for: Channel(id: 1, name: "A", number: 1)) == nil)
    }

    // MARK: - Search

    private let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded())

    private func makeListingsCache() -> EPGCache {
        let cache = EPGCache()
        cache.channels = [Channel(id: 1, name: "A", number: 1), Channel(id: 2, name: "B", number: 2, isCatchup: true, catchupDays: 2)]
        cache.merge([
            1: [
                .fixture(id: 1, name: "Morning News", start: now.addingTimeInterval(-7200)),
                .fixture(id: 2, name: "Hockey", start: now.addingTimeInterval(-600)),
                .fixture(id: 3, name: "Late News", start: now.addingTimeInterval(7200))
            ],
            2: [
                .fixture(id: 4, name: "News at Noon", start: now.addingTimeInterval(-10_800), channelId: 2),
                .fixture(id: 5, name: "World News", start: now.addingTimeInterval(3600), channelId: 2)
            ],
            3: [.fixture(id: 6, name: "News without a channel", start: now, channelId: 3)]
        ])
        return cache
    }

    @Test("Search finds nothing in an empty EPG")
    func searchEmpty() async {
        #expect(await EPGCache().searchPrograms(query: "news").isEmpty)
    }

    @Test("Search lists what is to come first, then the past, each by start")
    func searchOrder() async {
        let results = await makeListingsCache().searchPrograms(query: "NEWS")
        #expect(results.map(\.program.id) == [5, 3, 4, 1])
        #expect(results.map(\.channel.id) == [2, 1, 2, 1])
    }

    @Test("Topics match the programs to come, with the keyword as typed")
    func topicMatches() async {
        let matches = await makeListingsCache().matchingPrograms(keywords: ["News", "hockey"])
        #expect(matches.map(\.program.id) == [2, 5, 3])
        #expect(matches.map(\.matchedKeyword) == ["hockey", "News", "News"])
    }

    @Test("currentProgram returns the program on air")
    func currentProgramOnAir() {
        let cache = makeListingsCache()
        #expect(cache.currentProgram(for: cache.channels[0], at: now)?.id == 2)
        #expect(cache.currentProgram(for: cache.channels[0], at: now.addingTimeInterval(5000)) == nil)
    }

    @Test("A day holds the programs that overlap it")
    func programsOfDay() {
        let cache = EPGCache()
        cache.merge([1: [
            .fixture(id: 1, start: .at(22, day: 14)), .fixture(id: 2, start: .at(23, 30, day: 14)),
            .fixture(id: 3, start: .at(12)), .fixture(id: 4, start: .at(0, day: 16))
        ]])
        #expect(cache.programs(for: 1, on: .at(8)).map(\.id) == [2, 3])
        #expect(cache.earliestEPGDate == .at(22, day: 14))
    }

    @Test("The archive goes back as far as the catch-up channels and the guide do")
    func archiveDays() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int) throws -> Date { try #require(calendar.date(byAdding: .day, value: offset, to: today)) }
        let cache = EPGCache()
        #expect(cache.earliestArchiveDay == today)

        cache.channels = [Channel(id: 1, name: "A", number: 1, isCatchup: true, catchupDays: 3), Channel(id: 2, name: "B", number: 2)]
        #expect(cache.archiveDays == 3)
        cache.merge([1: [.fixture(id: 1, start: try day(-1).addingTimeInterval(3600))]])
        #expect(try cache.earliestArchiveDay == day(-1))
        cache.merge([1: [.fixture(id: 2, start: try day(-9))]])
        #expect(try cache.earliestArchiveDay == day(-3))
    }
}
