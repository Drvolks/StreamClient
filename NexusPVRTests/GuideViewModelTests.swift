//
//  GuideViewModelTests.swift
//  NexusPVRTests
//
//  The guide's day, timeline, filters and recordings
//

import Testing
import Foundation
@testable import NextPVR

@MainActor
struct GuideViewModelTests {
    private let calendar = Calendar.current
    private let vm = GuideViewModel()
    private var midnight: Date { calendar.startOfDay(for: Date()) }

    private func day(_ offset: Int) throws -> Date {
        try #require(calendar.date(byAdding: .day, value: offset, to: Date()))
    }

    // MARK: - Day navigation

    @Test("Today is as far back as the guide goes without catch-up (#119)")
    func previousDay() throws {
        #expect(!vm.allowsPastDates)
        #expect(!vm.canGoToPreviousDay)
        vm.previousDay()
        #expect(vm.isOnToday)

        vm.allowsPastDates = true
        #expect(vm.canGoToPreviousDay)
        vm.previousDay()
        #expect(try calendar.isDate(vm.selectedDate, inSameDayAs: day(-1)))
    }

    @Test("From another day, the guide goes back and forth by a day, or straight to now")
    func otherDays() throws {
        vm.nextDay()
        #expect(try calendar.isDate(vm.selectedDate, inSameDayAs: day(1)))
        #expect(!vm.isOnToday)
        #expect(vm.canGoToPreviousDay)
        vm.previousDay()
        #expect(vm.isOnToday)

        vm.selectedDate = try day(3)
        vm.scrollToNow()
        #expect(calendar.isDateInToday(vm.selectedDate))
    }

    // MARK: - Timeline (#140, #141)

    @Test("With catch-up the timeline starts at midnight, and the guide scrolls to reach now")
    func timeline() throws {
        #expect(vm.timeline.start == Date().halfHourStart)
        #expect(vm.scrollTarget() == nil)

        // Taking the current half-hour for granted left the guide at 00:00.
        vm.allowsPastDates = true
        #expect(vm.timeline.start == midnight)
        #expect(vm.scrollTarget() == Date().halfHourStart)

        vm.selectedDate = try day(1)
        #expect(try vm.timeline.start == calendar.startOfDay(for: day(1)))
    }

    @Test("Another day opens at midnight, or at the catch-up program to go back to")
    func scrollTargetOnAnotherDay() throws {
        vm.selectedDate = try day(2)
        let midnight = calendar.startOfDay(for: vm.selectedDate)
        #expect(vm.scrollTarget() == midnight)
        #expect(vm.scrollTarget(preferring: midnight.addingTimeInterval(20.6 * 3600)) == midnight.addingTimeInterval(20.5 * 3600))
        #expect(vm.scrollTarget(preferring: Date()) == midnight)
    }

    // MARK: - Channels and filters (#158)

    private let sports = ChannelGroup(name: "Sports")
    private let news = ChannelGroup(name: "News")

    private func makeCache() -> EPGCache {
        let cache = EPGCache()
        cache.channels = [
            Channel(id: 1, name: "Hockey", number: 1, groupIds: [sports.id]),
            Channel(id: 2, name: "Both", number: 2, groupIds: [sports.id, news.id]),
            Channel(id: 3, name: "Hockey Classics", number: 3)
        ]
        return cache
    }

    @Test("Without a guide there is nothing to show, nor to refresh")
    func withoutCache() async {
        let channel = Channel(id: 1, name: "A", number: 1)
        #expect(vm.channels.isEmpty)
        #expect(vm.programs(for: channel).isEmpty)
        #expect(vm.visiblePrograms(for: channel).isEmpty)
        await vm.refresh(using: PVRClient(config: ServerConfig(host: "demo", pin: "", useHTTPS: false)))
        #expect(vm.error == nil)
        #expect(!vm.hasLoaded)
    }

    @Test("A refresh that can't reach a server keeps the channels")
    func refreshUnconfigured() async {
        let cache = makeCache()
        vm.epgCache = cache
        await vm.refresh(using: PVRClient(config: ServerConfig(host: "", pin: "", useHTTPS: false)))
        #expect(vm.channels.count == 3)
    }

    @Test("A group narrows the guide to its channels, and a search narrows it further")
    func groupFilter() {
        let cache = makeCache()
        vm.epgCache = cache
        #expect(!vm.hasActiveFilters)
        #expect(vm.channels.count == 3)

        vm.selectedGroupId = news.id
        #expect(vm.hasActiveFilters)
        #expect(vm.channels.map(\.id) == [2])
        vm.selectedGroupId = sports.id
        #expect(vm.channels.map(\.id) == [1, 2])
        vm.channelSearchText = "hockey"
        #expect(vm.channels.map(\.id) == [1])

        vm.channelSearchText = ""
        vm.selectedGroupId = ChannelGroup(name: "Empty").id
        #expect(vm.channels.isEmpty)
        vm.selectedGroupId = nil
        #expect(!vm.hasActiveFilters)
        #expect(vm.channels.count == 3)
    }

    @Test("A filter is a group or a profile")
    func channelFilters() {
        vm.selectChannelFilter(.group, 3)
        #expect(vm.selectedGroupId == 3)
        #expect(vm.channelFilter(.group) == 3)
        #expect(vm.channelFilter(.profile) == nil)
        vm.selectChannelFilter(.profile, 5)
        #expect(vm.selectedProfileId == 5)
        #expect(vm.hasActiveFilters)
    }

    // MARK: - Recording lookup by program

    @Test("Finds the recording of a program")
    func recordingOfProgram() {
        let program = Program.fixture(id: 42, start: .at(20))
        #expect(vm.recording(of: program) == nil)
        vm.recordings = [.fixture(id: 10, start: .at(20), epgEventId: 42)]
        #expect(vm.recording(of: program)?.recordingStatus == .pending)
        #expect(vm.recordingId(for: program) == 10)
    }

    @Test("Falls back to the recording in progress on the same channel meanwhile")
    func overlappingRecording() {
        vm.recordings = [
            .fixture(id: 1, name: "Other", start: .at(19), minutes: 90, status: "recording", channelId: 7),
            .fixture(id: 2, name: "Later", start: .at(22), channelId: 8)
        ]
        #expect(vm.recordingId(for: .fixture(start: .at(20), channelId: 7)) == 1)
        #expect(vm.recordingId(for: .fixture(start: .at(20)), channelId: 7) == 1)
        #expect(vm.recordingId(for: .fixture(start: .at(21), channelId: 7)) == nil)
        #expect(vm.recordingId(for: .fixture(start: .at(22), channelId: 8)) == nil)
        #expect(vm.recording(of: .fixture(start: .at(20), channelId: 7)) == nil)
    }

    @Test("Details carry the recording, and the time to come back to")
    func detail() {
        vm.recordings = [.fixture(id: 10, start: .at(20))]
        let detail = vm.detail(of: .fixture(start: .at(20)), on: Channel(id: 1, name: "A", number: 1))
        #expect(detail.recordingId == 10)
        #expect(detail.guideReturnTime == .at(20))
    }
}
