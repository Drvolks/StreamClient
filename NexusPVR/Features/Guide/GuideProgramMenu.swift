//
//  GuideProgramMenu.swift
//  PVR Client
//
//  What a right-click or a long press on a program offers
//

import SwiftUI

#if !os(tvOS)
struct GuideProgramMenu: View {
    let program: Program
    let channel: Channel
    let viewModel: GuideViewModel
    let appState: AppState
    let client: PVRClient
    let onShowDetails: () -> Void

    var body: some View {
        let isAiring = program.isCurrentlyAiring
        // The recording in progress on this channel, even of another program,
        // only stands for the one on air.
        let recordingId = isAiring
            ? viewModel.recordingId(for: program, channelId: channel.id)
            : viewModel.recording(of: program)?.id

        if isAiring, let recordingId {
            Button("Watch from Beginning", systemImage: "play.fill") {
                viewModel.playFromStart(program, recordingId: recordingId, in: appState, using: client)
            }
            Button("Watch Live", systemImage: "dot.radiowaves.left.and.right") {
                viewModel.playLive(channel, in: appState, using: client)
            }
        }
        if !program.hasEnded && !appState.hideRecordings {
            if let recordingId {
                Button("Cancel Recording", systemImage: "xmark.circle") {
                    viewModel.cancelRecording(recordingId, using: client)
                }
            } else {
                Button("Record", systemImage: "record.circle") {
                    viewModel.record(program, on: channel, using: client)
                }
            }
        }
        Button("Details", systemImage: "info.circle", action: onShowDetails)
    }
}
#endif
