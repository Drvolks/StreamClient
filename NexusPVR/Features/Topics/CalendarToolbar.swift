//
//  CalendarToolbar.swift
//  PVR Client
//
//  The iOS calendar's stepper, filters and day / week switch
//

import SwiftUI

#if os(iOS)
struct CalendarToolbar: ToolbarContent {
    let controls: CalendarControls

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            HStack(spacing: 8) {
                stepButton("chevron.left", by: -1).disabled(!controls.canGoBack)
                Text(title)
                    .font(.archivo(15, .extraBold))
                    .textCase(.uppercase)
                    .foregroundStyle(MidnightPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                stepButton("chevron.right", by: 1)
            }
        }
        ToolbarItem(placement: .topBarTrailing) { filterMenu }
        ToolbarItem(placement: .topBarTrailing) {
            Picker("", selection: controls.$mode) {
                ForEach(CalendarMode.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
        }
    }

    /// A phone has no room for the month of a day.
    private var title: String {
        guard controls.mode == .day else { return controls.span.title }
        let day = controls.span.date
        return "\(day.formatted(.dateTime.weekday(.abbreviated))) \(day.formatted(.dateTime.day(.twoDigits)))"
    }

    private func stepButton(_ systemImage: String, by offset: Int) -> some View {
        Button { controls.move(offset) } label: {
            Image(systemName: systemImage).fontWeight(.semibold)
        }
    }

    private var filterMenu: some View {
        Menu {
            Button { controls.keyword = "" } label: {
                if controls.keyword.isEmpty {
                    Label("All", systemImage: "checkmark")
                } else {
                    Text("All")
                }
            }
            ForEach(controls.keywords, id: \.self) { keyword in
                Button { controls.keyword = keyword } label: {
                    Label(keyword, systemImage: keyword == controls.keyword ? "checkmark.circle.fill" : "circle.fill")
                }
                .tint(Theme.topicColor(keyword))
            }
            Divider()
            Toggle("Scheduled Only", systemImage: "record.circle", isOn: controls.$scheduledOnly)
        } label: {
            HStack(spacing: 4) {
                if controls.scheduledOnly {
                    Image(systemName: "record.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.recording)
                }
                if !controls.keyword.isEmpty {
                    Circle()
                        .fill(Theme.topicColor(controls.keyword))
                        .frame(width: 8, height: 8)
                }
                Text(controls.keyword.nonEmpty ?? "All")
                    .font(.caption)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10))
            }
        }
        .accessibilityIdentifier("calendar-filter-menu")
    }
}
#endif
