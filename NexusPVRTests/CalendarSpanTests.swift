//
//  CalendarSpanTests.swift
//  PVR ClientTests
//
//  The days the calendar shows, and how far it goes back
//

import Foundation
import Testing
@testable import NextPVR

struct CalendarSpanTests {
    // Wednesday, January 15, 2025.
    private let date = Date.at(14, 30)

    private func span(_ mode: CalendarMode) -> CalendarSpan { CalendarSpan(mode: mode, date: date) }

    @Test("A day, or the seven days of the week it is in")
    func days() {
        #expect(span(.day).days == [.at(0)])
        let week = span(.week).days
        #expect(week.count == 7)
        #expect(Calendar.current.component(.weekday, from: week[0]) == Calendar.current.firstWeekday)
        #expect(week.contains(.at(0)))
    }

    @Test("Goes back until the day, or the week, of the earliest program")
    func canGoBack() {
        #expect(!span(.day).canGoBack(to: .at(0)))
        #expect(span(.day).canGoBack(to: .at(0, day: 14)))
        #expect(!span(.week).canGoBack(to: span(.week).days[0]))
        #expect(span(.week).canGoBack(to: .at(0, day: 5)))
    }

    @Test("Moves by a day or a week, never before the earliest program")
    func moves() {
        #expect(span(.day).date(movedBy: 1, notBefore: .at(0)) == .at(14, 30, day: 16))
        #expect(span(.week).date(movedBy: -1, notBefore: .at(0, day: 1)) == .at(14, 30, day: 8))
        #expect(span(.week).date(movedBy: -1, notBefore: .at(0, day: 13)) == .at(0, day: 13))
    }

    @Test("Opens just before now, or before the first program of another day")
    func firstHour() {
        let channel = Channel(id: 1, name: "One", number: 1)
        let programs = [Date.at(0): [21, 18].map {
            MatchingProgram(program: .fixture(id: $0, start: .at($0)), channel: channel, matchedKeyword: "News")
        }]
        #expect(span(.day).firstHour(of: programs, now: .at(9, 10)) == 8)
        #expect(span(.day).firstHour(of: programs, now: .at(0, 10)) == 0)
        #expect(span(.day).firstHour(of: programs, now: .at(9, day: 20)) == 17)
        #expect(span(.day).firstHour(of: [:], now: .at(9, day: 20)) == 0)
    }

    @Test("A week's title names its month once")
    func title() {
        let title = span(.week).title
        #expect(title.components(separatedBy: Date.at(0).formatted(.dateTime.month(.abbreviated))).count == 2)
    }
}
