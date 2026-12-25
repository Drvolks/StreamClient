//
//  ScheduledChip.swift
//  PVR Client
//
//  Marks a row whose program will be recorded
//

import SwiftUI

struct ScheduledChip: View {
    @Environment(\.rowInk) private var ink

    var body: some View {
        MidnightChip(text: "Scheduled", ink: ink.secondary, line: ink.line)
            .accessibilityIdentifier("scheduled-indicator")
    }
}
