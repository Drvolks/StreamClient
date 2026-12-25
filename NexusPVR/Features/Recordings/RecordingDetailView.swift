//
//  RecordingDetailView.swift
//  PVR Client
//
//  A recording's details, and what can be done with it
//

import SwiftUI

struct RecordingDetailView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    let recording: Recording

    var body: some View {
        DetailSheet {
            #if os(tvOS)
            title
            DetailTimes(start: recording.startDate, end: recording.endDate, minutes: recording.durationMinutes)
            #else
            header
            facts
            #endif
            DetailDescription(description: recording.desc, genres: recording.genres, series: recording.seriesInfo)
        } actions: {
            if recording.recordingStatus == .recording {
                watchNowActions
            } else if recording.recordingStatus.isPlayable {
                playActions
            }
            deleteActions
        }
    }

    private var title: some View {
        DetailTitle(title: recording.cleanName, isLive: recording.isLiveBroadcast, isNew: recording.isNew)
    }

    #if !os(tvOS)
    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.spacingSM) {
            HStack {
                let status = recording.recordingStatus
                Text(status.displayName)
                    .fontWeight(.medium)
                    .foregroundStyle(status.statusColor)
                    .padding(.horizontal, Theme.spacingSM)
                    .padding(.vertical, Theme.spacingXS)
                    .background(status.statusColor.opacity(0.2), in: Capsule())
                Spacer()
                if (recording.recurring ?? 0) != 0 {
                    Label("Recurring", systemImage: "repeat")
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .font(.caption)

            title

            if let subtitle = recording.subtitle?.nonBlank {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var facts: some View {
        VStack(spacing: Theme.spacingSM) {
            fact("Channel", systemImage: "tv", recording.channel)
            fact("Date", systemImage: "calendar", recording.startDate?.formatted(date: .long, time: .omitted))
            if let start = recording.startDate, let end = recording.endDate {
                let times = [start, end].map { $0.formatted(date: .omitted, time: .shortened) }
                fact("Time", systemImage: "clock", times.joined(separator: " - "))
            }
            fact("Duration", systemImage: "timer", recording.durationMinutes.map { "\($0) minutes" })
            fact("Size", systemImage: "doc", recording.fileSizeFormatted)
            fact("Quality", systemImage: "sparkles.tv", recording.quality)
        }
        .detailPanel()
    }

    @ViewBuilder
    private func fact(_ label: String, systemImage: String, _ value: String?) -> some View {
        if let value {
            HStack {
                Label(label, systemImage: systemImage).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(value).foregroundStyle(Theme.textPrimary)
            }
            .font(.subheadline)
        }
    }
    #endif

    // MARK: - Actions

    @ViewBuilder
    private var watchNowActions: some View {
        #if os(tvOS)
        let hasStream = recording.file != nil
        #else
        let hasStream = true
        #endif
        if hasStream {
            DetailActionButton("Watch from Beginning", systemImage: "play.fill") { try await play(fromBeginning: true) }
            #if !DISPATCHERPVR
            if recording.hasResumePosition {
                lesserButton("Resume", systemImage: "arrow.clockwise") { try await play() }
            }
            #endif
        }
        if recording.channelId != nil {
            lesserButton("Watch Live", systemImage: "dot.radiowaves.left.and.right") {
                try await appState.playLive(recording, using: client)
            }
        }
    }

    @ViewBuilder
    private var playActions: some View {
        DetailActionButton("Play", systemImage: "play.fill") { try await play(fromBeginning: recording.isWatched) }
        if recording.hasResumePosition {
            lesserButton("Watch from Beginning", systemImage: "arrow.counterclockwise") {
                try await play(fromBeginning: true)
            }
        }
        #if !os(tvOS)
        DetailDownloadButton(source: .recording(id: recording.id), isProminent: isMac) {
            $0.download(recording, using: client)
        }
        .accessibilityIdentifier("download-recording-button")
        #endif
    }

    #if !os(tvOS)
    private var isMac: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }
    #endif

    @ViewBuilder
    private var deleteActions: some View {
        if appState.canManageRecordings {
            lesserButton(recording.deleteTitle, systemImage: "trash", role: .destructive) {
                try await client.cancelRecording(recordingId: recording.id)
            }
            #if !DISPATCHERPVR
            if recording.recordingStatus.isScheduled, let ruleId = recording.seriesRuleId {
                lesserButton("Cancel Series", systemImage: "arrow.2.squarepath", role: .destructive) {
                    try await client.cancelSeriesRecording(recurringId: ruleId)
                    NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
                }
            }
            #endif
        } else {
            Label("Managing recordings requires admin permissions", systemImage: "lock.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.warning)
        }
    }

    private func lesserButton(
        _ title: String, systemImage: String, role: ButtonRole? = nil, action: @escaping () async throws -> Void
    ) -> some View {
        DetailActionButton(
            title, systemImage: systemImage,
            isProminent: DetailActionButton.isProminentBelowMain, role: role, action: action
        )
    }

    private func play(fromBeginning: Bool = false) async throws {
        try await appState.play(recording, fromBeginning: fromBeginning, using: client)
    }
}

#Preview {
    RecordingDetailView(recording: .preview)
        .environmentObject(PVRClient())
        .environmentObject(AppState())
        .environmentObject(DownloadManager())
        .preferredColorScheme(.dark)
}
