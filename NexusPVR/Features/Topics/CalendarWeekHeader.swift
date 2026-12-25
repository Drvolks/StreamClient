//
//  CalendarWeekHeader.swift
//  PVR Client
//
//  The days of the week over the calendar
//

import SwiftUI

#if !os(tvOS)
struct CalendarWeekHeader: View {
    let days: [Date]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let isToday = Calendar.current.isDateInToday(day)
                VStack(spacing: 1) {
                    Text(day, format: .dateTime.weekday(.abbreviated))
                        .midnightKicker(9.5)
                        .foregroundStyle(isToday ? MidnightPalette.accent : MidnightPalette.inkSoft)
                    Text(day, format: .dateTime.day())
                        .font(.archivo(18, .extraBold))
                        .foregroundStyle(isToday ? MidnightPalette.accent : MidnightPalette.ink)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .midnightRule(isToday ? MidnightPalette.accent : .clear, height: 2)
            }
        }
        .padding(.leading, CalendarTimeline.hoursWidth)
        .background(MidnightPalette.railHead)
        .midnightRule(MidnightPalette.line)
    }
}
#endif
