//
//  CalendarTimeline.swift
//  PVR Client
//
//  The hours of the calendar, and a column of programs for each day
//

import SwiftUI

#if !os(tvOS)
struct CalendarTimeline: View {
    /// Tall, so a 15-minute program still gets a readable line.
    static let hourHeight: CGFloat = 80
    static let hoursWidth: CGFloat = 50

    let span: CalendarSpan
    /// By day.
    let programs: [Date: [MatchingProgram]]
    let scheduledProgramIds: Set<Int>
    let onSelect: (MatchingProgram) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                ZStack(alignment: .topLeading) {
                    hours
                    HStack(spacing: 0) {
                        ForEach(span.days, id: \.self) { day in
                            CalendarDayColumn(
                                day: day, programs: programs[day] ?? [],
                                scheduledProgramIds: scheduledProgramIds, onSelect: onSelect
                            )
                            .overlay(alignment: .leading) {
                                if span.mode == .week { Rectangle().fill(MidnightPalette.lineSoft).frame(width: 1) }
                            }
                        }
                    }
                    .padding(.leading, Self.hoursWidth)
                }
                .padding(.trailing, span.mode == .day ? Theme.spacingSM : 0)
            }
            .task(id: span) {
                // Once the hours are laid out.
                try? await Task.sleep(for: .milliseconds(150))
                proxy.scrollTo(span.firstHour(of: programs), anchor: .top)
            }
        }
    }

    /// The rules sit exactly on the hours, where the blocks are placed; the
    /// labels are centred on them.
    private var hours: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(MidnightPalette.lineSoft)
                        .frame(height: 1)
                        .padding(.leading, Self.hoursWidth + 4)
                    Text(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date(), format: .dateTime.hour())
                        .midnightMeta(10)
                        .foregroundStyle(MidnightPalette.inkSoft)
                        .frame(width: Self.hoursWidth, alignment: .trailing)
                        .offset(y: hour == 0 ? 0 : -6)
                }
                .frame(height: Self.hourHeight, alignment: .top)
                .id(hour)
            }
        }
    }
}
#endif
