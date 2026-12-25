//
//  GuideTimelineTests.swift
//  PVR ClientTests
//
//  The hours the guide shows for a day
//

import Foundation
import Testing
@testable import NextPVR

struct GuideTimelineTests {
    @Test("Today starts at the current half-hour")
    func today() {
        let timeline = GuideTimeline(day: .at(12), now: .at(14, 40))
        #expect(timeline.start == .at(14, 30))
        #expect(timeline.hourCount == 11)
        #expect(GuideTimeline(day: .at(12), now: .at(14, 10)).hourCount == 10)
    }

    @Test("The whole day shows when the past can be browsed (#119)")
    func pastHours() {
        let timeline = GuideTimeline(day: .at(12), now: .at(14, 40), includesPastHours: true)
        #expect(timeline.start == .at(0))
        #expect(timeline.hourCount == 24)
    }

    @Test("Another day is shown whole")
    func otherDay() {
        let timeline = GuideTimeline(day: .at(12, day: 17), now: .at(14, 40))
        #expect(timeline.start == .at(0, day: 17))
        #expect(timeline.hourCount == 24)
    }

    @Test("The guide stays wide enough late at night", arguments: [
        Date.at(20), .at(21), .at(22), .at(23), .at(23, 30)
    ])
    func lateAtNight(now: Date) {
        #expect(GuideTimeline(day: now, now: now).hourCount >= 6)
    }

    @Test("Lasts until the half-hour, the day or the past hours change")
    func isCurrent() {
        let timeline = GuideTimeline(day: .at(12), now: .at(14, 40))
        #expect(timeline.isCurrent(for: .at(20), now: .at(14, 59), includesPastHours: false))
        #expect(!timeline.isCurrent(for: .at(20), now: .at(15), includesPastHours: false))
        #expect(!timeline.isCurrent(for: .at(20, day: 16), now: .at(14, 40), includesPastHours: false))
        #expect(!timeline.isCurrent(for: .at(20), now: .at(14, 40), includesPastHours: true))
    }
}
