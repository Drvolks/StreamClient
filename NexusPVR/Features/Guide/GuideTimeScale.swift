//
//  GuideTimeScale.swift
//  PVR Client
//
//  Where times fall along the guide
//

import Foundation

nonisolated struct GuideTimeScale: Equatable {
    #if os(tvOS)
    static let minimumCellWidth: CGFloat = 80
    #else
    static let minimumCellWidth: CGFloat = 50
    #endif

    let start: Date
    let hours: Double
    let hourWidth: CGFloat

    var end: Date { start.addingTimeInterval(hours * 3600) }
    var width: CGFloat { CGFloat(hours) * hourWidth }

    func contains(_ date: Date) -> Bool {
        start <= date && date < end
    }

    /// From the leading edge; 0 for anything earlier.
    func offset(of date: Date) -> CGFloat {
        CGFloat(max(0, date.timeIntervalSince(start)) / 3600) * hourWidth
    }

    /// The part of a program between the two ends of the guide.
    func width(of program: Program) -> CGFloat {
        max(offset(of: min(program.endDate, end)) - offset(of: program.startDate), Self.minimumCellWidth)
    }

    /// How far to push the text of a program on air for it to read from
    /// `visible`, the time the guide opens at.
    func textInset(of program: Program, from visible: Date) -> CGFloat {
        max(0, offset(of: visible) - offset(of: program.startDate))
    }

    /// The whole hours on screen between two offsets, and one more on each
    /// side. Whole hours, so that scrolling only redraws the rows when it
    /// crosses one (#141).
    func hours(from leading: CGFloat, to trailing: CGFloat) -> Range<Date> {
        let first = max(0, floor(leading / hourWidth) - 1)
        let last = max(0, ceil(trailing / hourWidth) + 1)
        return start.addingTimeInterval(first * 3600)..<start.addingTimeInterval((last + 1) * 3600)
    }
}
