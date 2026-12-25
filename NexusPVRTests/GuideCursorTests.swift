//
//  GuideCursorTests.swift
//  PVR ClientTests
//
//  Moving through the tvOS guide with the remote
//

import Foundation
import Testing
@testable import NextPVR

struct GuideCursorTests {
    /// Every hour from 18:00 to 6:00.
    private let hourly = (0..<12).map { Program.fixture(id: $0, start: .at(18).addingTimeInterval(Double($0) * 3600)) }
    private let items = GuideHeaderItem.all(filters: [.group])

    private func focused(_ cursor: GuideCursor, _ programs: [Program]) -> Int? {
        let visible = cursor.visible(programs)
        return visible.indices.contains(cursor.column) ? visible[cursor.column].id : nil
    }

    @Test("Shows the programs of three hours")
    func window() {
        #expect(GuideCursor(anchor: .at(20)).visible(hourly).map(\.id) == [2, 3, 4])
        #expect(GuideCursor(anchor: .at(20, 30)).visible(hourly).map(\.id) == [2, 3, 4, 5])
    }

    @Test("Right moves along the row, then scrolls on to the next program")
    func right() {
        var cursor = GuideCursor(anchor: .at(20))
        cursor.moveRight(programs: hourly)
        cursor.moveRight(programs: hourly)
        #expect(focused(cursor, hourly) == 4)
        #expect(cursor.windowStart == .at(20))
        cursor.moveRight(programs: hourly)
        #expect(focused(cursor, hourly) == 5)
        #expect(cursor.windowStart == .at(20, 30))
    }

    @Test("Right through a row without programs only moves the window, up to 18 hours")
    func rightWithoutPrograms() {
        var cursor = GuideCursor(anchor: .at(1))
        for _ in 0..<50 { cursor.moveRight(programs: []) }
        #expect(cursor.windowStart == .at(19))
        #expect(cursor.column == 0)
    }

    @Test("Left goes back one program at a time, without jumping to the right edge (#152)")
    func left() {
        var cursor = GuideCursor(anchor: .at(20))
        for _ in 0..<5 { cursor.moveRight(programs: hourly) }
        #expect(focused(cursor, hourly) == 6)
        // 3 twice: the window moves back before the program ahead of it shows.
        for id in [5, 4, 3, 3, 2] {
            let moved = cursor.moveLeft(programs: hourly, browsesPast: false)
            #expect(moved)
            #expect(focused(cursor, hourly) == id)
        }
    }

    @Test("Left stops at the anchor when the past can't be browsed")
    func leftEdge() {
        var cursor = GuideCursor(anchor: .at(20))
        let moved = cursor.moveLeft(programs: hourly, browsesPast: false)
        #expect(!moved)
        #expect(cursor.windowStart == .at(20))
    }

    @Test("Left goes back to midnight with catch-up, no further")
    func leftToMidnight() {
        var cursor = GuideCursor(anchor: .at(1, 30))
        var moves = 0
        while cursor.moveLeft(programs: [], browsesPast: true) { moves += 1 }
        #expect(moves == 3)
        #expect(cursor.windowStart == .at(0))
    }

    @Test("Left stays on the first program of a row while the window moves back")
    func leftOnFirstProgram() {
        var cursor = GuideCursor(anchor: .at(18, 30))
        let moved = cursor.moveLeft(programs: hourly, browsesPast: true)
        #expect(moved)
        #expect(focused(cursor, hourly) == 0)
    }

    @Test("Up and down keep the column inside the row")
    func rows() {
        var cursor = GuideCursor(anchor: .at(20))
        let rows = [hourly, [hourly[2]], []]
        cursor.moveRight(programs: rows[0])
        cursor.moveRight(programs: rows[0])
        cursor.moveDown(rowCount: 3) { rows[$0] }
        #expect((cursor.row, cursor.column) == (1, 0))
        cursor.moveDown(rowCount: 3) { rows[$0] }
        cursor.moveDown(rowCount: 3) { rows[$0] }
        #expect(cursor.row == 2)
        _ = cursor.moveUp { rows[$0] }
        #expect(cursor.row == 1)
    }

    @Test("Up from the first row goes to the header, then leaves the guide")
    func header() {
        var cursor = GuideCursor(anchor: .at(20))
        var moved = cursor.moveUp { _ in hourly }
        #expect(moved)
        #expect(cursor.isInHeader)
        #expect(cursor.headerItem == .nextDay)
        moved = cursor.moveUp { _ in hourly }
        #expect(!moved)

        cursor.moveDown(rowCount: 3) { _ in hourly }
        #expect(cursor.row == 0)
        cursor.moveRight(programs: hourly)
        _ = cursor.moveUp { _ in hourly }
        #expect(cursor.headerItem == .search)
    }

    @Test("Left and right in the header stop at its ends")
    func headerItems() {
        #expect(items == [.previousDay, .nextDay, .search, .filter(.group), .refresh])
        var cursor = GuideCursor(anchor: .at(20))
        for _ in 0..<5 { cursor.moveInHeader(by: 1, items: items) }
        #expect(cursor.headerItem == .refresh)
        for _ in 0..<9 { cursor.moveInHeader(by: -1, items: items) }
        #expect(cursor.headerItem == .previousDay)
    }

    @Test("Scrolls just enough to keep the focused row on screen")
    func keepInView() {
        var cursor = GuideCursor(anchor: .at(20))
        func down(_ times: Int) {
            for _ in 0..<times {
                cursor.moveDown(rowCount: 10) { _ in [] }
                cursor.keepInView(visibleRows: 4, rowCount: 10)
            }
        }
        down(3)
        #expect(cursor.topRow == 0)
        down(1)
        #expect(cursor.topRow == 1)
        down(20)
        #expect((cursor.row, cursor.topRow) == (9, 6))
        for _ in 0..<4 {
            _ = cursor.moveUp { _ in [] }
            cursor.keepInView(visibleRows: 4, rowCount: 10)
        }
        #expect((cursor.row, cursor.topRow) == (5, 5))
    }

    @Test("Another day starts over at the top; the same one keeps the channel")
    func days() {
        var cursor = GuideCursor(anchor: .at(20))
        cursor.moveDown(rowCount: 5) { _ in hourly }
        cursor.moveRight(programs: hourly)

        let now = Date()
        cursor.show(now, insteadOf: now)
        #expect((cursor.row, cursor.column) == (1, 0))
        #expect(cursor.windowStart <= now)
        #expect(now.timeIntervalSince(cursor.windowStart) < 1800)

        cursor.show(.at(12), insteadOf: now)
        #expect((cursor.row, cursor.column) == (0, 0))
        #expect(cursor.windowStart == .at(0))
    }
}
