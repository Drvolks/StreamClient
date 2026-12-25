//
//  GuideTimeScaleTests.swift
//  PVR ClientTests
//
//  Where times fall along the guide
//

import Foundation
import Testing
@testable import NextPVR

struct GuideTimeScaleTests {
    private let scale = GuideTimeScale(start: .at(0), hours: 24, hourWidth: 200)

    @Test("The guide opens on the half-hour in progress", arguments: [
        (Date.at(9, 7), Date.at(9)), (.at(9), .at(9)), (.at(9, 29), .at(9)),
        (.at(9, 30), .at(9, 30)), (.at(9, 47), .at(9, 30)), (.at(9, 59), .at(9, 30)),
        (.at(0, 15), .at(0)), (.at(23, 45), .at(23, 30))
    ])
    func halfHourStart(time: Date, expected: Date) {
        #expect(time.halfHourStart == expected)
    }

    @Test("Offsets grow with the hours, and stop at the leading edge")
    func offsets() {
        #expect(scale.offset(of: .at(0)) == 0)
        #expect(scale.offset(of: .at(2, 30)) == 500)
        #expect(scale.offset(of: .at(23, day: 14)) == 0)
        #expect(scale.width == 4800)
    }

    @Test("Only the part of a program inside the guide is drawn")
    func widths() {
        #expect(scale.width(of: .fixture(start: .at(10))) == 200)
        #expect(scale.width(of: .fixture(start: .at(23, 30, day: 14), minutes: 90)) == 200)
        #expect(scale.width(of: .fixture(start: .at(23), minutes: 180)) == 200)
        #expect(scale.width(of: .fixture(start: .at(10), minutes: 1)) == GuideTimeScale.minimumCellWidth)
    }

    @Test("The end is not part of the guide")
    func contains() {
        #expect(scale.contains(.at(0)))
        #expect(scale.contains(.at(23, 59)))
        #expect(!scale.contains(.at(0, day: 16)))
        #expect(!scale.contains(.at(23, day: 14)))
    }

    @Test("A program that started before the visible edge has its text pushed to it", arguments: [
        (Date.at(7), Date.at(9), CGFloat(400)), (.at(7), .at(9, 30), 500), (.at(8, 30), .at(9), 100),
        (.at(9), .at(9), 0), (.at(9, 15), .at(9), 0)
    ])
    func textInset(start: Date, visible: Date, inset: CGFloat) {
        #expect(scale.textInset(of: .fixture(start: start), from: visible) == inset)
    }

    @Test("A program from the day before only counts from midnight")
    func textInsetFromMidnight() {
        #expect(scale.textInset(of: .fixture(start: .at(22, day: 14)), from: .at(1)) == 200)
    }

    @Test("Draws the hours on screen and one more on each side (#141)")
    func renderedHours() {
        #expect(scale.hours(from: 1000, to: 1400) == .at(4)..<Date.at(9))
        #expect(scale.hours(from: 1010, to: 1390) == .at(4)..<Date.at(9))
        #expect(scale.hours(from: -72, to: 300) == .at(0)..<Date.at(4))
    }
}
