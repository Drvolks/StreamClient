//
//  PlaybackSessionDetailView.swift
//  PVR Client
//
//  The log of one playback session
//

import SwiftUI

struct PlaybackSessionDetailView: View {
    let session: PlaybackSession
    #if os(tvOS)
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var export: LogExport?
    /// Lines per focusable block: the remote scrolls by moving focus, and one
    /// stop per line would make a 600-line log very slow to get through.
    private static let linesPerBlock = 6
    #endif

    private var summary: [(label: String, value: String)] {
        var rows = [
            ("Stream", session.title),
            ("Started", session.startedAt.formatted(date: .abbreviated, time: .standard)),
            ("Duration", EventLogExporter.formatDuration(session.duration())),
            ("Outcome", session.outcome.summary),
            ("Errors", "\(session.errorCount)"),
            ("Warnings", "\(session.warningCount)")
        ]
        if let host = session.host { rows.insert(("Host", host), at: 1) }
        if session.omittedLineCount > 0 { rows.append(("Omitted", "\(session.omittedLineCount) lines")) }
        return rows
    }

    @ViewBuilder
    private func itemView(_ item: PlaybackLogItem) -> some View {
        switch item {
        case .line(let line):
            PlaybackLogLineView(line: line)
        case .omission(let count):
            Text("… \(count) lines omitted …")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    #if os(tvOS)
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(kicker: "Event Log", title: "Playback Session") {
                PlaybackSessionIcon(session: session)
            } trailing: {
                MidnightButton(title: "Share", systemImage: "qrcode") { export = .session(session) }
            }
            .focusSection()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.spacingSM) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(summary, id: \.label) { row in
                            HStack(alignment: .firstTextBaseline, spacing: Theme.spacingMD) {
                                Text(row.label)
                                    .foregroundStyle(Theme.textTertiary)
                                    .frame(width: 180, alignment: .leading)
                                Text(row.value)
                                    .foregroundStyle(row.label == "Outcome" && session.outcome.isFailure ? Theme.error : Theme.textPrimary)
                            }
                            .font(.caption)
                        }
                    }
                    .padding(.vertical, Theme.spacingSM)

                    let items = session.items
                    ForEach(Array(stride(from: 0, to: items.count, by: Self.linesPerBlock)), id: \.self) { start in
                        Button {} label: {
                            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                                ForEach(items[start...].prefix(Self.linesPerBlock), content: itemView)
                            }
                        }
                        .buttonStyle(TVLogRowButtonStyle())
                    }
                }
                .padding(Theme.spacingLG)
            }
        }
        // A full-screen cover is transparent on tvOS: without a background
        // the Event Log underneath shows through.
        .background(MidnightGradients.ground(colorScheme).ignoresSafeArea())
        .onExitCommand { dismiss() }
        .fullScreenCover(item: $export, content: TVLogShareView.init)
    }
    #else
    var body: some View {
        List {
            Section("Summary") {
                ForEach(summary, id: \.label) { row in
                    LabeledContent(row.label) {
                        Text(row.value)
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                    }
                    .font(.callout)
                }
            }
            Section("Log") {
                ForEach(session.items, content: itemView)
                    .textSelection(.enabled)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .navigationTitle("Playback")
        .toolbar {
            ToolbarItem(placement: .automatic) { LogShareLink(export: .session(session)) }
        }
    }
    #endif
}
