//
//  RecordingContextMenu.swift
//  PVR Client
//
//  The menu of a recording in a list
//

import SwiftUI

struct RecordingContextMenu: View {
    @ObservedObject var viewModel: RecordingsViewModel
    let recording: Recording
    let appState: AppState
    #if !os(tvOS)
    let downloads: DownloadManager
    #endif

    var body: some View {
        if recording.recordingStatus == .recording {
            RecordingInProgressButtons(viewModel: viewModel, recording: recording, appState: appState)
        } else if recording.recordingStatus.isPlayable {
            item("Play", "play.fill") { viewModel.play(recording, in: appState) }
            if recording.hasResumePosition {
                item("Watch from Beginning", "arrow.counterclockwise") {
                    viewModel.playFromBeginning(recording, in: appState)
                }
            }
            #if !os(tvOS)
            let isDownloaded = downloads.hasDownload(for: .recording(id: recording.id))
            item(isDownloaded ? "In Downloads" : "Download",
                 isDownloaded ? "checkmark.circle.fill" : "arrow.down.circle") {
                downloads.download(recording, using: viewModel.client)
            }
            .disabled(isDownloaded)
            #endif
        }
        item("Details", "info.circle") { viewModel.selectedRecording = recording }
        Divider()
        #if os(macOS)
        item(recording.deleteTitle, "trash", role: .destructive) { viewModel.pendingDelete = recording }
        #else
        item(recording.deleteTitle, "trash", role: .destructive) { viewModel.delete(recording) }
        #endif
    }

    private func item(
        _ title: String, _ systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void
    ) -> some View {
        Button(title, systemImage: systemImage, role: role, action: action)
    }
}
