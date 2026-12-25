//
//  GuideCursor.swift
//  PVR Client
//
//  Where the remote is in the tvOS guide, and the hours on screen. The guide
//  moves its own focus: going past the edge of the window scrolls it by
//  half-hours, on to the program next to the one that was focused (#152).
//

import Foundation

nonisolated struct GuideCursor {
    /// The row of the page's header.
    static let headerRow = -1
    static let windowHours = 3.0
    /// 18 hours, in half-hours.
    static let furthestOffset = 36

    private(set) var row = 0
    /// Among the row's programs on screen.
    private(set) var column = 0
    private(set) var topRow = 0
    private(set) var headerItem = GuideHeaderItem.search
    /// Now, or midnight on another day.
    private var anchor: Date
    /// Half-hours between the anchor and the leading edge.
    private var offset = 0

    init(anchor: Date = Date().halfHourStart) {
        self.anchor = anchor
    }

    var isInHeader: Bool { row == Self.headerRow }
    var windowStart: Date { anchor.addingTimeInterval(Double(offset) * 1800) }

    /// Not limited to the selected day, nor to what `Date()` says is still to
    /// come: cells would vanish from a window that stays put.
    func visible(_ programs: [Program]) -> [Program] {
        let end = windowStart.addingTimeInterval(Self.windowHours * 3600)
        return programs.filter { $0.endDate > windowStart && $0.startDate < end }
    }

    // MARK: - Moving

    /// The moves return false at the edge, where the sidebar takes over.
    /// `programs` gives those of a row.
    mutating func moveUp(programs: (Int) -> [Program]) -> Bool {
        if isInHeader { return false }
        if row == 0 {
            row = Self.headerRow
            headerItem = column == 0 ? .nextDay : .search
        } else {
            row -= 1
            clampColumn(programs(row))
        }
        return true
    }

    mutating func moveDown(rowCount: Int, programs: (Int) -> [Program]) {
        guard isInHeader || row < rowCount - 1 else { return }
        row += 1
        clampColumn(programs(row))
    }

    /// `browsesPast`: whether the window can go back before now, to midnight.
    mutating func moveLeft(programs: [Program], browsesPast: Bool) -> Bool {
        if column > 0 {
            column -= 1
            return true
        }
        let halfHoursSinceMidnight = Int(anchor.timeIntervalSince(Calendar.current.startOfDay(for: anchor)) / 1800)
        guard offset > (browsesPast ? -halfHoursSinceMidnight : 0) else { return false }
        let focused = visible(programs).first
        offset -= 1
        let shown = visible(programs)
        // The same one again when nothing comes before it.
        column = focused.flatMap { focused in
            shown.lastIndex { $0.startDate < focused.startDate } ?? shown.firstIndex { $0.startDate == focused.startDate }
        } ?? 0
        return true
    }

    mutating func moveRight(programs: [Program]) {
        let shown = visible(programs)
        if column < shown.count - 1 {
            column += 1
            return
        }
        if offset < Self.furthestOffset { offset += 1 } else if !shown.isEmpty { return }
        guard let focused = shown.last else {
            column = 0
            return
        }
        let next = visible(programs)
        column = next.firstIndex { $0.startDate > focused.startDate } ?? max(0, next.count - 1)
    }

    mutating func moveInHeader(by step: Int, items: [GuideHeaderItem]) {
        let index = items.firstIndex(of: headerItem).map { $0 + step } ?? 0
        headerItem = items[min(max(0, index), items.count - 1)]
    }

    private mutating func clampColumn(_ programs: [Program]) {
        column = min(column, max(0, visible(programs).count - 1))
    }

    // MARK: - Jumping

    mutating func moveToFirstChannel() {
        (row, column, topRow) = (0, 0, 0)
    }

    /// Scrolls just enough to keep the focused row on screen.
    mutating func keepInView(visibleRows: Int, rowCount: Int) {
        guard !isInHeader else { return }
        if row < topRow {
            topRow = row
        } else if row >= topRow + visibleRows {
            topRow = min(max(0, rowCount - visibleRows), row - visibleRows + 1)
        }
    }

    mutating func returnToNow() {
        anchor = Date().halfHourStart
        offset = 0
    }

    /// The same day again (back from the player) keeps the focused channel,
    /// but not the program: the window has moved.
    mutating func show(_ day: Date, insteadOf previous: Date) {
        let calendar = Calendar.current
        returnToNow()
        if !calendar.isDateInToday(day) { anchor = calendar.startOfDay(for: day) }
        if calendar.isDate(day, inSameDayAs: previous) {
            column = 0
        } else {
            moveToFirstChannel()
        }
    }
}
