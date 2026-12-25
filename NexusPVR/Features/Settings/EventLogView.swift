//
//  EventLogView.swift
//  PVR Client
//
//  Network requests and playback sessions recorded for debugging
//

import SwiftUI

struct EventLogView: View {
    @State private var snapshot: [NetworkEvent] = []
    @State private var sessions: [UUID: PlaybackSession] = [:]
    @State private var filter: EventLogFilter = .all
    @State private var expandedEventIds: Set<UUID> = []
    #if os(tvOS)
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSession: PlaybackSession?
    @State private var export: LogExport?
    #else
    @State private var showsCopied = false
    #endif
    private let eventLog: NetworkEventLog

    init(eventLog: NetworkEventLog = Dependencies.networkEventLog) {
        self.eventLog = eventLog
    }

    var body: some View {
        content
            .onAppear(perform: reload)
    }

    private var currentExport: LogExport { .eventLog(events: snapshot, sessions: sessions) }

    private func reload() {
        snapshot = eventLog.events
        sessions = eventLog.sessions
    }

    private func clear() {
        eventLog.clear()
        reload()
    }

    /// Newest first, narrowed by the filter, each with the playback session it
    /// stands for.
    private var entries: [(event: NetworkEvent, session: PlaybackSession?)] {
        snapshot.reversed()
            .map { event in (event, event.sessionId.flatMap { sessions[$0] }) }
            .filter { filter.includes($0.event, session: $0.session) }
    }

    @ViewBuilder
    private var rows: some View {
        let entries = entries
        if entries.isEmpty {
            Text(filter.emptyMessage)
                .foregroundStyle(Theme.textTertiary)
        }
        ForEach(entries, id: \.event.id) { entry in
            row(entry.event, session: entry.session)
        }
    }

    /// A playback session opens its log; a request shows its full error.
    @ViewBuilder
    private func row(_ event: NetworkEvent, session: PlaybackSession?) -> some View {
        let label = EventLogRow(event: event, session: session, isExpanded: expandedEventIds.contains(event.id))
        #if os(tvOS)
        Button {
            if let session { selectedSession = session } else { toggleExpanded(event) }
        } label: { label }
            .buttonStyle(TVLogRowButtonStyle())
        #else
        if let session {
            NavigationLink { PlaybackSessionDetailView(session: session) } label: { label }
        } else {
            Button { toggleExpanded(event) } label: { label.contentShape(Rectangle()) }
                .buttonStyle(.plain)
        }
        #endif
    }

    private func toggleExpanded(_ event: NetworkEvent) {
        expandedEventIds.formSymmetricDifference([event.id])
    }

    #if os(tvOS)
    private var content: some View {
        VStack(spacing: 0) {
            PageHeader(kicker: "Settings", title: "Event Log") {} trailing: {
                ForEach(EventLogFilter.allCases) { option in
                    Button { filter = option } label: {
                        Text(option.label).tvPill(
                            ink: filter == option ? MidnightPalette.fieldInk : MidnightPalette.ink,
                            fill: filter == option ? MidnightPalette.accent : .clear
                        )
                    }
                    .buttonStyle(TVMidnightButtonStyle())
                }
                if !snapshot.isEmpty {
                    MidnightButton(title: "Share", systemImage: "qrcode") { export = currentExport }
                    MidnightButton(title: "Clear", isDestructive: true, action: clear)
                }
            }
            .focusSection()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.spacingSM) { rows }
                    .padding(Theme.spacingLG)
            }
            .focusSection()
        }
        .onExitCommand { dismiss() }
        .fullScreenCover(item: $selectedSession, content: PlaybackSessionDetailView.init)
        .fullScreenCover(item: $export, content: TVLogShareView.init)
    }
    #else
    private var content: some View {
        List {
            Section {
                Picker("Show", selection: $filter) {
                    ForEach(EventLogFilter.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("event-log-filter")
            }
            Section { rows }
        }
        #if os(macOS)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        #else
        .listStyle(.insetGrouped)
        .refreshable { reload() }
        #endif
        .navigationTitle("Event Log")
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                #if os(macOS)
                Button("Refresh", systemImage: "arrow.clockwise", action: reload)
                #endif
                if !snapshot.isEmpty {
                    LogShareLink(export: currentExport)
                    Button(
                        showsCopied ? "Copied" : "Copy All", systemImage: showsCopied ? "checkmark" : "doc.on.doc",
                        action: copyLog
                    )
                    Button("Clear", systemImage: "trash", role: .destructive, action: clear)
                }
            }
        }
    }

    private func copyLog() {
        let text = currentExport.makeText()
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
        showsCopied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            showsCopied = false
        }
    }
    #endif
}
