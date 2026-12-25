//
//  MacCalendarHeader.swift
//  PVR Client
//
//  The macOS calendar's header: the days it shows, a stepper, a "Today" pill,
//  the filters and the day / week switch
//

import SwiftUI

#if os(macOS)
struct MacCalendarHeader: View {
    let controls: CalendarControls
    let onToday: () -> Void

    var body: some View {
        PageHeader(kicker: "Calendar", title: controls.span.title, spacing: 12) {
            MacStepper(unit: controls.mode.rawValue.lowercased(), canGoBack: controls.canGoBack, onMove: controls.move)
            Button("Today", action: onToday)
                .buttonStyle(MacHeaderPillStyle())
                .accessibilityIdentifier("calendar-today-button")
        } trailing: {
            scheduledToggle
            MidnightPicker(
                title: "Topic", selection: controls.$keyword,
                options: [("All topics", "")] + controls.keywords.map { ($0, $0) }
            )
            modeSwitch
        }
    }

    private var scheduledToggle: some View {
        let isOn = controls.scheduledOnly
        return Button { controls.scheduledOnly.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: isOn ? "record.circle.fill" : "record.circle")
                    .font(.system(size: 11, weight: .heavy))
                Text("Scheduled")
            }
        }
        .buttonStyle(MacHeaderPillStyle(isFilled: isOn))
        .midnightOutline()
        .help("Show only programs scheduled to be recorded")
        .accessibilityLabel("Scheduled only")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("calendar-scheduled-only")
    }

    private var modeSwitch: some View {
        HStack(spacing: 0) {
            ForEach(CalendarMode.allCases, id: \.self) { mode in
                let isSelected = controls.mode == mode
                Button(mode.rawValue) { controls.mode = mode }
                    .buttonStyle(MacHeaderPillStyle(isFilled: isSelected))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .midnightOutline()
    }
}
#endif
