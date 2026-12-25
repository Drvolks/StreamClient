//
//  CalendarDayColumn.swift
//  PVR Client
//
//  A day's programs on the calendar, side by side when they overlap
//

import SwiftUI

#if !os(tvOS)
struct CalendarDayColumn: View {
    let day: Date
    let programs: [MatchingProgram]
    let scheduledProgramIds: Set<Int>
    let onSelect: (MatchingProgram) -> Void

    private let hourHeight = CalendarTimeline.hourHeight

    var body: some View {
        let slots = CalendarBlockLayout.layout(
            programs.map { .init(id: $0.id, start: $0.program.startDate, end: $0.program.endDate) },
            hourHeight: hourHeight, minHeight: 20
        )
        GeometryReader { geometry in
            ForEach(programs) { item in
                if let slot = slots[item.id] {
                    let width = geometry.size.width / CGFloat(slot.totalColumns)
                    block(item, height: slot.height)
                        .frame(width: width)
                        .offset(x: width * CGFloat(slot.column), y: offset(of: item.program.startDate))
                }
            }
            if Calendar.current.isDateInToday(day) {
                TimelineView(.everyMinute) { context in
                    Rectangle()
                        .fill(MidnightPalette.accent)
                        .frame(height: 2)
                        .offset(y: offset(of: context.date) - 1)
                }
                .allowsHitTesting(false)
            }
        }
        .frame(height: 24 * hourHeight)
    }

    private func offset(of date: Date) -> CGFloat {
        CGFloat(date.timeIntervalSince(day) / 3600) * hourHeight
    }

    private func block(_ item: MatchingProgram, height: CGFloat) -> some View {
        Button { onSelect(item) } label: {
            CalendarBlock(
                program: item.program,
                channel: item.channel,
                topicColor: Theme.topicColor(item.matchedKeyword),
                height: height,
                isScheduled: scheduledProgramIds.contains(item.program.id),
                isCatchupAvailable: item.channel.hasCatchup(of: item.program)
            )
            .padding(.horizontal, 1)
        }
        .buttonStyle(.plain)
    }
}
#endif
