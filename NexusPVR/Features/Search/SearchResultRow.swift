//
//  SearchResultRow.swift
//  PVR Client
//
//  A program found by a search, or in a channel's catch-up. On tvOS the whole
//  row is one button, which does what its label says.
//

import SwiftUI

struct SearchResultRow: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @StateObject private var viewModel: ProgramRowViewModel
    private let onRecordingChanged: () -> Void
    private let onShowDetails: (ProgramDetail) -> Void

    init(
        _ result: MatchingProgram,
        onRecordingChanged: @escaping () -> Void,
        onShowDetails: @escaping (ProgramDetail) -> Void
    ) {
        _viewModel = StateObject(wrappedValue: ProgramRowViewModel(program: result.program, channel: result.channel))
        self.onRecordingChanged = onRecordingChanged
        self.onShowDetails = onShowDetails
    }

    private var program: Program { viewModel.program }
    private var channel: Channel { viewModel.channel }
    private var hasCatchup: Bool { channel.hasCatchup(of: program) }

    var body: some View {
        row
            .accessibilityIdentifier("search-result-\(program.id)")
            .task {
                if appState.showsRecordings {
                    await viewModel.checkIfScheduled(using: client)
                }
            }
    }

    #if os(tvOS)
    private var row: some View {
        let action = tvAction
        return Button {
            guard !viewModel.isProcessing else { return }
            action.perform()
        } label: {
            HStack(spacing: Theme.spacingLG) {
                icon(size: 80)
                VStack(alignment: .leading, spacing: Theme.spacingSM) {
                    summary
                    HStack(spacing: Theme.spacingMD) {
                        Label(channel.name, systemImage: "tv")
                        Label { airDate } icon: { Image(systemName: "clock") }
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    note
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                actionLabel(action.label)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, Theme.spacingLG)
                    .padding(.vertical, Theme.spacingMD)
            }
            .padding()
        }
        .buttonStyle(.card)
        .contextMenu {
            Button("Details", systemImage: "info.circle", action: showDetails)
        }
        .disabled(!action.isEnabled || viewModel.isProcessing)
    }

    /// Selecting a program from the archive opens its details, which own that
    /// playback (#119).
    private var tvAction: (label: ProgramRowAction, isEnabled: Bool, perform: () -> Void) {
        if !program.hasEnded {
            return appState.showsRecordings
                ? (recordAction, true, toggleRecording)
                : (ProgramRowAction(title: "Details", systemImage: "info.circle"), true, showDetails)
        }
        let perform: (() -> Void)? = viewModel.existingRecording.map { recording in
            { Task { try? await appState.play(recording, using: client) } }
        }
        if viewModel.isScheduled {
            return (recordAction, perform != nil || hasCatchup, perform ?? showDetails)
        } else if let perform {
            return (ProgramRowAction(title: "Watch Recording", systemImage: "play.circle.fill"), true, perform)
        } else if hasCatchup {
            let label = ProgramRowAction(title: "Watch Catch-up", systemImage: "play.circle.fill", color: Theme.catchup)
            return (label, true, showDetails)
        }
        return (ProgramRowAction(title: "Ended", systemImage: "clock", color: Theme.textTertiary), false, {})
    }
    #else
    private var row: some View {
        HStack(spacing: Theme.spacingMD) {
            icon(size: 48)
            VStack(alignment: .leading, spacing: Theme.spacingXS) {
                summary
                HStack {
                    Text(channel.name)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    Spacer()
                    if !program.hasEnded && appState.showsRecordings { recordButton }
                }
                airDate
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                note
            }
        }
        .padding(.vertical, Theme.spacingSM)
        .contentShape(Rectangle())
        .onTapGesture(perform: showDetails)
    }

    private var recordButton: some View {
        Button(action: toggleRecording) {
            actionLabel(recordAction)
                .font(.caption)
                .padding(.horizontal, Theme.spacingSM)
                .padding(.vertical, Theme.spacingXS)
                .background(recordAction.color.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isProcessing)
    }
    #endif

    // MARK: - Shared parts

    private func icon(size: CGFloat) -> some View {
        CachedAsyncImage(url: try? client.channelIconURL(channelId: channel.id)) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            Image(systemName: "tv")
                .font(.tvScaled(size: size * 0.45))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private var summary: some View {
        if program.isCurrentlyAiring {
            Label("Live", systemImage: "circle.fill")
                .font(.caption)
                .foregroundStyle(Theme.accent)
        }
        HStack(spacing: 6) {
            Text(program.cleanName)
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer()
            if program.shouldShowLiveBadge { StatusBadge.live() }
            if hasCatchup {
                StatusBadge.catchup()
            } else if program.shouldShowNewBadge {
                StatusBadge.new()
            }
        }
        if let description = program.desc?.nonEmpty {
            Text(description)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
        }
    }

    private var airDate: Text {
        Text("\(program.startDate, style: .date) at \(program.startDate, style: .time)")
    }

    @ViewBuilder
    private var note: some View {
        if let note = viewModel.earlierRecordingNote {
            let isRecorded = viewModel.existingRecording != nil
            Label(note, systemImage: isRecorded ? "checkmark.circle" : "clock.badge.checkmark")
                .font(.caption)
                .foregroundStyle(isRecorded ? Theme.warning : Theme.success)
        }
    }

    private var recordAction: ProgramRowAction {
        if viewModel.isRecording {
            ProgramRowAction(title: "Recording", systemImage: "record.circle", color: Theme.recording)
        } else if viewModel.isScheduled {
            ProgramRowAction(title: "Scheduled", systemImage: "checkmark.circle.fill", color: Theme.success)
        } else {
            ProgramRowAction(title: "Record", systemImage: "record.circle")
        }
    }

    private func actionLabel(_ action: ProgramRowAction) -> some View {
        HStack(spacing: Theme.spacingXS) {
            if viewModel.isProcessing {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: action.systemImage)
                Text(action.title)
            }
        }
        .foregroundStyle(action.color)
    }

    private func toggleRecording() {
        viewModel.toggleRecording(using: client, onChanged: onRecordingChanged)
    }

    private func showDetails() {
        onShowDetails(viewModel.detail)
    }
}
