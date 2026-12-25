//
//  DownloadRow.swift
//  PVR Client
//
//  A download: queued, running, ready to watch, or failed
//

import SwiftUI

#if !os(tvOS)
struct DownloadRow: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var downloads: DownloadManager
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    let item: DownloadItem
    /// Resumes a part-watched download, starts any other from the beginning.
    let onPlay: () -> Void
    let onPlayFromStart: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Theme.spacingMD) {
            details
                // Claims every point the buttons don't need.
                .frame(maxWidth: .infinity, alignment: .leading)
            #if os(macOS)
            facts
            #endif
            actions
                .layoutPriority(1)
        }
        .midnightRow()
        #if os(macOS)
        .onTapGesture(count: 2) {
            if item.state == .completed { onPlay() }
        }
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("download-row")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Theme.Row.spacing) {
            // Two lines: truncating it to one loses the episode or event that
            // distinguishes two recordings of the same show.
            Text(item.title).rowText(.title, lines: 2)
            if let subtitle = item.subtitle?.nonEmpty {
                Text(subtitle).rowText(.description, lines: 1)
            }
            if let airing = item.airingText {
                Text(airing).rowText(.meta)
            }
            status
        }
    }

    @ViewBuilder
    private var status: some View {
        switch item.state {
        case .queued:
            Label("Waiting…", systemImage: "clock").rowText(.meta)
        case .running(let seconds, let bytes):
            if let fraction = DownloadPolicy.progress(writtenSeconds: seconds, expectedDuration: item.expectedDuration) {
                MidnightProgressBar(fraction: fraction, width: Theme.Row.barWidth)
                    .padding(.top, 2)
            } else {
                ProgressView().controlSize(.small)
            }
            Text(DownloadItem.progressText(seconds: seconds, bytes: bytes)).rowText(.meta)
        case .completed:
            #if os(iOS)
            if let facts = [item.lengthText, item.byteSize?.fileSizeText, item.formatText].dotted {
                Text(facts).rowText(.meta)
            }
            #endif
            if case .resume(let fraction) = item.watchState {
                MidnightProgressBar.watched(fraction)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.archivo(12, .extraBold))
                .foregroundStyle(MidnightPalette.danger)
                .lineLimit(3)
        }
    }

    private func retry() {
        Task { await downloads.retry(item, using: client) }
    }

    private func remove() {
        Task { await downloads.remove(item) }
    }

    #if os(macOS)
    private var facts: some View {
        let isCompleted = item.state == .completed
        return MidnightRowFacts(
            facts: isCompleted ? [item.lengthText, item.byteSize?.fileSizeText, item.formatText] : []
        ) {
            switch item.state {
            case .queued, .running: MidnightFieldChip(text: "Downloading", size: Theme.Row.chip)
            case .completed: WatchStateChip(state: item.watchState)
            case .failed: MidnightChip.failed
            }
        }
    }

    private var actions: some View {
        MidnightActionStrip {
            if item.state == .completed {
                MidnightActionCell(
                    systemImage: "play.fill", help: item.hasResumePosition ? "Resume" : "Play", action: onPlay
                )
                .accessibilityIdentifier("download-play-button")
                MidnightActionCell(
                    systemImage: "gobackward", help: "Start over",
                    isEnabled: item.watchState != .new, action: onPlayFromStart
                )
                MidnightActionCell(systemImage: "folder", help: "Show in Finder") {
                    guard let url = downloads.fileURL(for: item) else { return }
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            } else if !item.state.isActive {
                MidnightActionCell(systemImage: "arrow.clockwise", help: "Retry", action: retry)
                    .accessibilityIdentifier("download-retry-button")
            }
            MidnightActionCell(
                systemImage: item.state.isActive ? "xmark" : "trash",
                help: item.state.isActive ? "Cancel download" : "Delete download",
                hoverFill: MidnightPalette.danger, action: remove
            )
            .accessibilityIdentifier("download-remove-button")
        }
    }
    #else
    @ViewBuilder
    private var actions: some View {
        // On a phone the words would take the width the title and channel need.
        if horizontalSizeClass == .compact {
            buttons.labelStyle(.iconOnly)
        } else {
            buttons
        }
    }

    private var buttons: some View {
        HStack(spacing: Theme.spacingSM) {
            if item.state == .completed {
                Button(item.hasResumePosition ? "Resume" : "Play", systemImage: "play.fill", action: onPlay)
                    .accessibilityIdentifier("download-play-button")
                if item.hasResumePosition {
                    Button("Start Over", systemImage: "arrow.counterclockwise", action: onPlayFromStart)
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("download-restart-button")
                }
                // Sharing is how a file leaves the app, "Save to Files" included.
                if let fileURL = downloads.fileURL(for: item) {
                    ShareLink(item: fileURL) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .labelStyle(.iconOnly)
                }
            } else if !item.state.isActive {
                Button("Retry", systemImage: "arrow.clockwise", action: retry)
                    .accessibilityIdentifier("download-retry-button")
            }
            Button(
                item.state.isActive ? "Cancel" : "Delete",
                systemImage: item.state.isActive ? "xmark" : "trash",
                role: .destructive, action: remove
            )
            .labelStyle(.iconOnly)
            .accessibilityIdentifier("download-remove-button")
        }
        .buttonStyle(MidnightOutlineButtonStyle())
    }
    #endif
}
#endif
