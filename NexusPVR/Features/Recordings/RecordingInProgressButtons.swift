//
//  RecordingInProgressButtons.swift
//  PVR Client
//
//  The ways to watch a recording that is still being made
//

import SwiftUI

struct RecordingInProgressButtons: View {
    @ObservedObject var viewModel: RecordingsViewModel
    let recording: Recording
    let appState: AppState

    var body: some View {
        if recording.file != nil {
            Button("Watch from Beginning", systemImage: "play.fill") {
                viewModel.playFromBeginning(recording, in: appState)
            }
            #if !DISPATCHERPVR
            if recording.hasResumePosition {
                Button("Resume", systemImage: "arrow.clockwise") { viewModel.play(recording, in: appState) }
            }
            #endif
        }
        if recording.channelId != nil {
            Button("Watch Live", systemImage: "dot.radiowaves.left.and.right") {
                viewModel.playLive(recording, in: appState)
            }
        }
    }
}
