//
//  DetailTimes.swift
//  PVR Client
//
//  When a program or recording airs, in its details
//

import SwiftUI

struct DetailTimes: View {
    let start: Date?
    let end: Date?
    let minutes: Int?

    var body: some View {
        HStack {
            if let start {
                #if os(iOS)
                // The popover is narrow: a short date leaves the times room
                // to stay on one line.
                Text(start, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                #else
                Text(start, style: .date)
                #endif
            }
            Spacer(minLength: 4)
            if let start, let end {
                HStack(spacing: Theme.spacingXS) {
                    Text(start, style: .time)
                    Text("-")
                    Text(end, style: .time)
                }
                .fixedSize()
            }
            Spacer(minLength: 4)
            if let minutes {
                Text("\(minutes) min").fixedSize()
            }
        }
        .lineLimit(1)
        .font(.subheadline)
        .foregroundStyle(Theme.textSecondary)
    }
}
