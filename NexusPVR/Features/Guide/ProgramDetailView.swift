//
//  ProgramDetailView.swift
//  PVR Client
//
//  A program's details: what it is, how to watch it and how to record it
//

import SwiftUI

struct ProgramDetailView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @StateObject private var viewModel: ProgramDetailViewModel

    private var program: Program { viewModel.detail.program }
    private var channel: Channel { viewModel.detail.channel }

    init(_ detail: ProgramDetail, onRecordingChanged: (() -> Void)? = nil) {
        _viewModel = StateObject(wrappedValue: ProgramDetailViewModel(detail, onRecordingChanged: onRecordingChanged))
    }

    var body: some View {
        DetailSheet {
            header
            VStack(spacing: Theme.spacingSM) {
                DetailTimes(start: program.startDate, end: program.endDate, minutes: program.durationMinutes)
                #if !os(tvOS)
                genres
                #endif
            }
            .detailPanel()
            DetailDescription(description: program.desc, genres: program.genres, series: program.seriesInfo)
        } actions: {
            watchActions
            recordActions
        }
        .task { await viewModel.load(using: client) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.spacingSM) {
            #if os(tvOS)
            channelIcon.frame(width: 120, height: 120)
            #else
            HStack(spacing: Theme.spacingSM) {
                if channel.hasIcon {
                    channelIcon.frame(height: 40)
                } else {
                    Text(channel.name)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                }
                if program.isCurrentlyAiring {
                    Label("Live", systemImage: "circle.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                }
            }
            #endif

            DetailTitle(
                title: program.cleanName,
                isLive: program.shouldShowLiveBadge, isNew: program.shouldShowNewBadge,
                isRecording: viewModel.isScheduled ? viewModel.recordingInProgress != nil : nil
            )

            #if !os(tvOS)
            if let subtitle = program.subtitle?.nonBlank {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            #endif
        }
    }

    private var channelIcon: some View {
        CachedAsyncImage(url: try? client.channelIconURL(channelId: channel.id)) { image in
            image.resizable().aspectRatio(contentMode: .fit)
        } placeholder: {
            #if os(tvOS)
            Image(systemName: "tv").foregroundStyle(Theme.textTertiary)
            #else
            ProgressView()
            #endif
        }
    }

    @ViewBuilder
    private var genres: some View {
        if let genres = program.genres, !genres.isEmpty {
            HStack {
                ForEach(genres, id: \.self) { genre in
                    Text(genre)
                        .font(.caption)
                        .padding(.horizontal, Theme.spacingSM)
                        .padding(.vertical, Theme.spacingXS)
                        .background(Theme.surfaceElevated.opacity(0.8), in: Capsule())
                }
            }
            .foregroundStyle(Theme.textSecondary)
        }
    }

    // MARK: - Watch

    @ViewBuilder
    private var watchActions: some View {
        let completed = viewModel.isScheduled ? nil : viewModel.completedRecording
        if let completed {
            DetailActionButton("Watch Recording", systemImage: "play.circle.fill") {
                try await appState.play(completed, using: client)
            }
        }
        // Offered even when there is a recording: the archive may be a
        // different, or better, copy. The recording stays the main action.
        if channel.hasCatchup(of: program) {
            catchupButton("Watch Catch-up", systemImage: "play.circle.fill", isProminent: completed == nil)
                .accessibilityIdentifier("watch-catchup-button")
            #if !os(tvOS)
            downloadButton
            #endif
        }
        if program.isCurrentlyAiring { watchNowActions }
    }

    @ViewBuilder
    private var watchNowActions: some View {
        if let recording = viewModel.recordingInProgress, recording.file != nil {
            DetailActionButton("Watch from Beginning", systemImage: "play.fill") {
                try await appState.play(recording, fromBeginning: true, using: client)
            }
            #if !DISPATCHERPVR
            if recording.hasResumePosition {
                DetailActionButton("Resume", systemImage: "arrow.clockwise") {
                    try await appState.play(recording, using: client)
                }
            }
            #endif
        }
        DetailActionButton("Watch Live", systemImage: "play.fill") {
            try await appState.playLive(channel, program: program.name, using: client)
        }
        .accessibilityIdentifier("watch-live-button")
        // From the archive, unless a recording already offers it just above.
        // It needs the channel's UUID, which may not be loaded yet.
        if channel.canStartOver(program), client.channelUUID(forChannelId: channel.id) != nil,
           viewModel.completedRecording == nil, viewModel.recordingInProgress == nil {
            catchupButton("Watch from Beginning", systemImage: "backward.end.fill", fromBeginning: true)
                .accessibilityIdentifier("watch-from-beginning-catchup-button")
        }
    }

    private func catchupButton(
        _ title: String, systemImage: String, isProminent: Bool = true, fromBeginning: Bool = false
    ) -> some View {
        DetailActionButton(title, systemImage: systemImage, isProminent: isProminent) {
            try await appState.playCatchup(
                program, on: channel, fromBeginning: fromBeginning, guideReturnTime: viewModel.detail.guideReturnTime,
                using: client
            )
        }
    }

    #if !os(tvOS)
    /// Dispatcharr only records what hasn't aired yet: the archive is the only
    /// copy of a past program, and it ages out.
    private var downloadButton: some View {
        let channelUuid = client.channelUUID(forChannelId: channel.id) ?? ""
        return DetailDownloadButton(
            source: .catchup(channelUuid: channelUuid, start: program.startDate), closesDetails: true
        ) {
            try $0.download(program, on: channel, using: client)
        }
        .accessibilityIdentifier("download-catchup-button")
    }
    #endif

    // MARK: - Record

    @ViewBuilder
    private var recordActions: some View {
        if program.hasEnded || appState.hideRecordings {
            EmptyView()
        } else if !appState.canManageRecordings {
            Label("Recording requires admin permissions", systemImage: "lock.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.warning)
        } else {
            if viewModel.isScheduled {
                recordButton(
                    "Cancel Recording", systemImage: "xmark.circle",
                    isProminent: DetailActionButton.isProminentBelowMain, action: viewModel.cancelRecording
                )
                .accessibilityIdentifier("cancel-recording-button")
            } else {
                recordButton("Record", systemImage: "record.circle", action: viewModel.record)
                    .accessibilityIdentifier("record-button")
            }
            if viewModel.isSeriesScheduled {
                recordButton(
                    "Cancel Series", systemImage: "arrow.2.squarepath",
                    isProminent: DetailActionButton.isProminentBelowMain, action: viewModel.cancelSeries
                )
            } else if !viewModel.isScheduled, program.seriesInfo != nil {
                #if DISPATCHERPVR
                recordButton("Record Series (New)", systemImage: "arrow.2.squarepath") {
                    try await viewModel.recordSeries(mode: "new", using: $0)
                }
                recordButton("Record Series (All)", systemImage: "arrow.2.squarepath") {
                    try await viewModel.recordSeries(mode: "all", using: $0)
                }
                #else
                recordButton("Record Series", systemImage: "arrow.2.squarepath", action: viewModel.recordSeries)
                #endif
            }
        }
    }

    private func recordButton(
        _ title: String, systemImage: String, isProminent: Bool = true,
        action: @escaping (PVRClient) async throws -> Void
    ) -> some View {
        DetailActionButton(title, systemImage: systemImage, isProminent: isProminent, closesDetails: false) {
            try await action(client)
        }
    }
}

#Preview {
    ProgramDetailView(ProgramDetail(program: .preview, channel: Channel(id: 1, name: "ABC", number: 7)))
        .environmentObject(PVRClient())
        .environmentObject(AppState())
        .environmentObject(DownloadManager())
        .preferredColorScheme(.dark)
}
