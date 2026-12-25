//
//  RecordingListRow.swift
//  PVR Client
//
//  A recording in the page's lists: its row with everything it can do
//

import SwiftUI

struct RecordingListRow: View {
    @EnvironmentObject private var appState: AppState
    #if !os(tvOS)
    @EnvironmentObject private var downloads: DownloadManager
    #endif
    @ObservedObject var viewModel: RecordingsViewModel
    let recording: Recording
    var isInSeries = false

    var body: some View {
        row
            .contextMenu {
                #if os(tvOS)
                RecordingContextMenu(viewModel: viewModel, recording: recording, appState: appState)
                #else
                RecordingContextMenu(
                    viewModel: viewModel, recording: recording, appState: appState, downloads: downloads
                )
                #endif
            }
            .confirmationDialog("Resume Playback", isPresented: $viewModel.resumeRecording.isPresent(recording)) {
                Button("Resume") { viewModel.play(recording, in: appState) }
                Button("Watch from Beginning") { viewModel.playFromBeginning(recording, in: appState) }
                Button("Cancel", role: .cancel) {}
            } message: {
                if let position = recording.playbackPosition {
                    Text("\(recording.cleanName)\nStopped at \(Double(position).clockText)")
                }
            }
            #if !os(tvOS)
            // On the row, not the page, so the system anchors it to the row.
            .confirmationDialog(
                recording.recordingStatus.isScheduled ? "Cancel Recording" : "Delete Recording",
                isPresented: $viewModel.pendingDelete.isPresent(recording),
                titleVisibility: .visible
            ) {
                Button(recording.deleteTitle, role: .destructive) { viewModel.delete(recording) }
            } message: {
                Text(recording.recordingStatus.isScheduled
                     ? "\(recording.cleanName) won't be recorded."
                     : "\(recording.cleanName) will be deleted from the server.")
            }
            #endif
            #if os(iOS)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                    viewModel.delete(recording)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            #endif
    }

    private var matchedTopic: String? {
        TopicMatcher.matchedKeyword(
            name: recording.name, subtitle: recording.subtitle, desc: recording.desc, in: appState.topicKeywords
        )
    }

    #if os(tvOS)
    private var row: some View {
        Button {
            viewModel.select(recording, in: appState)
        } label: {
            RecordingRow(
                recording: recording,
                matchedTopic: matchedTopic,
                isInSeries: isInSeries,
                durationWarning: viewModel.durationWarning(for: recording)
            )
        }
        .buttonStyle(TVMidnightButtonStyle())
    }
    #else
    private var row: some View {
        RecordingRow(
            recording: recording,
            matchedTopic: matchedTopic,
            isInSeries: isInSeries,
            durationWarning: durationWarning,
            onPlay: play,
            onPlayFromBeginning: { viewModel.playFromBeginning(recording, in: appState) },
            onInfo: { viewModel.selectedRecording = recording },
            onDelete: { viewModel.pendingDelete = recording }
        )
        #if os(macOS)
        .onTapGesture(count: 2) { viewModel.select(recording, in: appState) }
        #else
        .onTapGesture { viewModel.select(recording, in: appState) }
        #endif
    }

    #if os(macOS)
    private var durationWarning: String? { nil }

    private func play() {
        viewModel.resumeOrRestart(recording, in: appState)
    }
    #else
    private var durationWarning: String? { viewModel.durationWarning(for: recording) }

    private func play() {
        // One being recorded can also be watched live: ask.
        if recording.recordingStatus == .recording {
            viewModel.inProgressRecording = recording
        } else {
            viewModel.resumeOrRestart(recording, in: appState)
        }
    }
    #endif
    #endif
}
