//
//  TopicProgramRow.swift
//  PVR Client
//
//  A program that matches a topic. On tvOS, select records it (or cancels the
//  recording); its details are in the context menu.
//

import SwiftUI

struct TopicProgramRow: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @StateObject private var viewModel: ProgramRowViewModel
    private let onWatch: () -> Void
    private let onRecordingChanged: () -> Void
    private let onShowDetails: (ProgramDetail) -> Void

    init(
        _ item: MatchingProgram,
        onWatch: @escaping () -> Void,
        onRecordingChanged: @escaping () -> Void,
        onShowDetails: @escaping (ProgramDetail) -> Void
    ) {
        _viewModel = StateObject(wrappedValue: ProgramRowViewModel(program: item.program, channel: item.channel))
        self.onWatch = onWatch
        self.onRecordingChanged = onRecordingChanged
        self.onShowDetails = onShowDetails
    }

    private var program: Program { viewModel.program }
    private var isSet: Bool { viewModel.isScheduled || viewModel.isRecording }
    private var canRecord: Bool { appState.showsRecordings && !program.hasEnded }

    var body: some View {
        row
            .accessibilityIdentifier("topic-program-\(program.id)")
            .task {
                if appState.showsRecordings {
                    await viewModel.checkIfScheduled(using: client)
                }
            }
    }

    #if os(tvOS)
    private var row: some View {
        Button {
            guard !viewModel.isProcessing else { return }
            if canRecord { toggleRecording() } else { showDetails() }
        } label: {
            HStack(alignment: .top, spacing: Theme.spacingLG) {
                details
                Spacer(minLength: Theme.spacingSM)
                MidnightRowFacts {
                    chip
                    if viewModel.isProcessing {
                        ProgressView()
                    } else {
                        TVFocusedHint(text: !canRecord ? "Details" : isSet ? "Cancel recording" : "Record")
                    }
                }
            }
            .midnightRow(isOnNow: program.isCurrentlyAiring)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(TVMidnightButtonStyle())
        .contextMenu {
            Button("Details", systemImage: "info.circle", action: showDetails)
        }
    }
    #elseif os(macOS)
    private var row: some View {
        HStack(alignment: .top, spacing: Theme.spacingMD) {
            details
            Spacer(minLength: Theme.spacingSM)
            MidnightRowFacts { chip }
            MidnightActionStrip {
                MidnightActionCell(
                    systemImage: "play.fill", help: "Watch", isEnabled: program.isCurrentlyAiring, action: onWatch
                )
                recordCell
                MidnightActionCell(systemImage: "info.circle", help: "Info", action: showDetails)
            }
        }
        .midnightRow(isOnNow: program.isCurrentlyAiring)
        .onTapGesture(count: 2, perform: showDetails)
        .accessibilityElement(children: .contain)
    }
    #else
    private var row: some View {
        HStack(alignment: .top, spacing: 12) {
            details
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 8) {
                chip
                if canRecord {
                    MidnightActionStrip { recordCell }
                }
            }
        }
        .midnightRow(isOnNow: program.isCurrentlyAiring)
        .onTapGesture(perform: showDetails)
    }
    #endif

    private var details: some View {
        VStack(alignment: .leading, spacing: Theme.Row.spacing) {
            #if os(iOS)
            Text(program.cleanName).rowText(.title, lines: 2)
            Text(viewModel.airingText).rowText(.meta)
            if program.shouldShowLiveBadge || program.shouldShowNewBadge {
                HStack(spacing: 5) { badges }
            }
            #else
            MidnightRowTitle(program.cleanName) { badges }
            Text(viewModel.airingText).rowText(.meta)
            #endif
            if let description = viewModel.description {
                Text(description).rowText(.description)
            }
            if let note = viewModel.earlierRecordingNote {
                Text(note).rowText(.note)
            }
        }
    }

    @ViewBuilder
    private var badges: some View {
        if program.shouldShowLiveBadge { StatusBadge.live() }
        if program.shouldShowNewBadge { StatusBadge.new() }
    }

    @ViewBuilder
    private var chip: some View {
        if viewModel.isRecording {
            MidnightChip.recording
        } else if viewModel.isScheduled {
            ScheduledChip()
        } else if program.isCurrentlyAiring {
            MidnightFieldChip(text: "On now", size: Theme.Row.chip)
        }
    }

    #if !os(tvOS)
    private var recordCell: some View {
        MidnightActionCell(
            systemImage: isSet ? "record.circle.fill" : "record.circle",
            help: isSet ? "Cancel recording" : "Record",
            isEnabled: canRecord,
            isBusy: viewModel.isProcessing,
            tint: isSet ? Theme.recording : nil,
            action: toggleRecording
        )
    }
    #endif

    private func toggleRecording() {
        viewModel.toggleRecording(using: client, onChanged: onRecordingChanged)
    }

    private func showDetails() {
        onShowDetails(viewModel.detail)
    }
}
