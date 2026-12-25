//
//  RecordingRow.swift
//  PVR Client
//
//  A recording in a list (Midnight): episode number, title and badges, air time
//  and channel, description and resume bar, with its state, length and size. On
//  iOS and macOS an action strip plays, starts over, shows the details and
//  deletes. On tvOS the row is the label of a button, and inverts with the focus.
//

import SwiftUI

struct RecordingRow: View {
    let recording: Recording
    var matchedTopic: String?
    /// Whether it is listed under its series' name.
    var isInSeries = false
    /// A duration problem found while checking the stream, if any.
    var durationWarning: String?
    #if !os(tvOS)
    /// Resumes a part-watched recording, plays any other from the start.
    let onPlay: () -> Void
    let onPlayFromBeginning: () -> Void
    let onInfo: () -> Void
    let onDelete: () -> Void
    #endif

    @Environment(\.rowInk) private var ink

    private var status: RecordingStatus { recording.recordingStatus }
    private var watchState: RecordingWatchState { RecordingWatchState(recording) }

    var body: some View {
        layout
            .midnightRow()
            #if os(tvOS)
            .accessibilityElement(children: .combine)
            #else
            .accessibilityElement(children: .contain)
            #endif
            .accessibilityIdentifier("recording-row-\(recording.id)")
    }

    #if os(iOS)
    /// Too narrow for columns: the badges get their own line, and the facts
    /// share one with the buttons.
    private var layout: some View {
        VStack(alignment: .leading, spacing: Theme.Row.spacing) {
            title {
                Spacer(minLength: 6)
                RecordingStateChip(recording: recording).fixedSize()
            }
            airing
            if recording.isLiveBroadcast || matchedTopic != nil {
                HStack(spacing: 5) { badges }
            }
            text
            HStack(alignment: .bottom, spacing: 8) {
                if let facts = [recording.lengthText, recording.fileSizeFormatted].dotted {
                    Text(facts).rowText(.note)
                }
                Spacer(minLength: 0)
                actionStrip
            }
            .padding(.top, 3)
            progress
        }
    }
    #else
    private var layout: some View {
        HStack(alignment: .top, spacing: Theme.spacingMD) {
            VStack(alignment: .leading, spacing: Theme.Row.spacing) {
                title { badges }
                airing
                text
                progress
            }
            Spacer(minLength: Theme.spacingSM)
            MidnightRowFacts(facts: [recording.lengthText, recording.fileSizeFormatted]) {
                RecordingStateChip(recording: recording)
            }
            #if os(macOS)
            actionStrip
            #endif
        }
    }
    #endif

    private func title(@ViewBuilder badges: () -> some View) -> some View {
        MidnightRowTitle(
            code: recording.seriesInfo?.shortDisplayString,
            recording.displayTitle(inSeries: isInSeries),
            badges: badges
        )
    }

    @ViewBuilder
    private var badges: some View {
        if recording.isLiveBroadcast { StatusBadge.live() }
        if let matchedTopic { TopicTag(topic: matchedTopic) }
    }

    @ViewBuilder
    private var airing: some View {
        if let airing = recording.airingText {
            Text(airing).rowText(.meta)
        }
    }

    @ViewBuilder
    private var text: some View {
        if let description = recording.displayDescription(inSeries: isInSeries) {
            Text(description).rowText(.description)
        }
        if let durationWarning {
            Label(durationWarning, systemImage: "exclamationmark.triangle.fill")
                .font(.archivo(Theme.Row.note + 1, .extraBold))
                .foregroundStyle(ink.isFocused ? ink.primary : Theme.warning)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private var progress: some View {
        if status == .recording {
            #if !os(macOS)
            TimelineView(.periodic(from: .now, by: 30)) { context in
                if let fraction = recording.recordedFraction(at: context.date) {
                    MidnightProgressBar(fraction: fraction, fill: Theme.recording, width: Theme.Row.barWidth)
                        .padding(.top, 2)
                }
            }
            #endif
        } else if case .resume(let fraction) = watchState {
            MidnightProgressBar.watched(fraction)
        }
    }

    #if !os(tvOS)
    private var actionStrip: some View {
        let isPlayable = status.isPlayable || status == .recording
        // Starting over only means something once the recording was played.
        let canStartOver = isPlayable && watchState != .new
        return MidnightActionStrip {
            MidnightActionCell(
                systemImage: "play.fill", help: recording.isResumable ? "Resume" : "Play",
                isEnabled: isPlayable, action: onPlay
            )
            MidnightActionCell(
                systemImage: "gobackward", help: "Play from the beginning",
                isEnabled: canStartOver, action: onPlayFromBeginning
            )
            MidnightActionCell(systemImage: "info.circle", help: "Info", action: onInfo)
            MidnightActionCell(
                systemImage: "trash", help: status.isScheduled ? "Cancel recording" : "Delete",
                hoverFill: MidnightPalette.danger, action: onDelete
            )
        }
    }
    #endif
}
