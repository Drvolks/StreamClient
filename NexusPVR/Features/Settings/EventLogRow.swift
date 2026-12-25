//
//  EventLogRow.swift
//  PVR Client
//
//  A request or a playback session in the Event Log
//

import SwiftUI

struct EventLogRow: View {
    let event: NetworkEvent
    /// The playback session this row stands for, if it is one.
    let session: PlaybackSession?
    /// Shows the full error detail instead of the first lines.
    var isExpanded = false

    private var hasFailed: Bool { session?.hasProblems ?? !event.isSuccess }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.spacingSM) {
            if let session {
                PlaybackSessionIcon(session: session)
                    .font(.caption)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(event.timestamp, format: .dateTime.hour().minute().second())
                        .foregroundStyle(Theme.textTertiary)
                    if let session {
                        playbackStatus(session)
                    } else {
                        request
                    }
                }
                .font(.caption)
                if let session {
                    Text(session.title)
                        .foregroundStyle(Theme.textSecondary)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if let host = session == nil ? event.host : session?.host {
                    Text(host)
                        .foregroundStyle(Theme.textTertiary)
                        .font(.caption2)
                        .lineLimit(1)
                        .accessibilityLabel("Host \(host)")
                }
                if let detail = session.map(summary) ?? event.errorDetail {
                    Text(detail)
                        .foregroundStyle(hasFailed ? Theme.error : session == nil ? Theme.textSecondary : Theme.textTertiary)
                        .font(.caption2)
                        .lineLimit(isExpanded ? nil : session == nil ? 3 : 2)
                }
            }
            #if os(tvOS)
            if session != nil {
                Image(systemName: "chevron.right")
                    .foregroundStyle(Theme.textTertiary)
                    .font(.caption)
            }
            #endif
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var request: some View {
        Text(event.method)
            .foregroundStyle(Theme.textSecondary)
            .fontWeight(.medium)
        Text(event.path)
            .foregroundStyle(hasFailed ? Theme.error : Theme.textPrimary)
            .lineLimit(isExpanded ? nil : 1)
        Spacer()
        if let status = event.statusCode.map(String.init) ?? (hasFailed ? "ERR" : nil) {
            Text(status)
                .foregroundStyle(hasFailed ? Theme.error : Theme.success)
                .fontWeight(.medium)
        }
        if event.durationMs > 0 {
            Text("\(event.durationMs)ms")
                .foregroundStyle(Theme.textTertiary)
        }
    }

    @ViewBuilder
    private func playbackStatus(_ session: PlaybackSession) -> some View {
        let (label, color) = switch session.outcome {
        case .inProgress: ("Playing", Theme.success)
        case .ended: ("Ended", Theme.textSecondary)
        case .failed: ("Failed", Theme.error)
        }
        Text("Playback")
            .foregroundStyle(Theme.textPrimary)
            .fontWeight(.semibold)
        Spacer()
        Text(session.errorCount > 0 && !session.outcome.isFailure ? "\(label), errors" : label)
            .foregroundStyle(session.hasProblems ? Theme.error : color)
            .fontWeight(.medium)
    }

    private func summary(_ session: PlaybackSession) -> String {
        var parts = [EventLogExporter.formatDuration(session.duration())]
        if case .failed(let reason) = session.outcome { parts.append(reason) }
        if session.errorCount > 0 { parts.append(session.errorCount.counted("error")) }
        if session.warningCount > 0 { parts.append(session.warningCount.counted("warning")) }
        parts.append((session.lines.count + session.omittedLineCount).counted("line"))
        return parts.joined(separator: " · ")
    }
}
