//
//  RecordingStateChip.swift
//  PVR Client
//
//  The state of a recording: being made, to come, failed, or how much of it was
//  watched
//

import SwiftUI

struct RecordingStateChip: View {
    let recording: Recording

    @Environment(\.rowInk) private var ink

    var body: some View {
        switch recording.recordingStatus {
        case .recording: MidnightChip.recording
        case .conflict: MidnightChip(text: "Conflict", ink: MidnightPalette.danger, line: ink.line)
        case .pending: MidnightChip(text: "Scheduled", ink: ink.secondary, line: ink.line)
        case .failed: MidnightChip.failed
        default: WatchStateChip(state: RecordingWatchState(recording))
        }
    }
}
