//
//  SettingsAdvancedRows.swift
//  PVR Client
//
//  Settings > Advanced
//

import SwiftUI

struct SettingsAdvancedRows: View {
    @EnvironmentObject private var model: SettingsViewModel
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var eventLog = Dependencies.networkEventLog

    var body: some View {
        SettingsPicker("Deinterlacing", subtitle: model.deinterlaceMode.summary, selection: $model.deinterlaceMode, label: \.label)
        eventLogRow
            #if !os(macOS)
            .navigationDestination(isPresented: $appState.settings.showsEventLog) { EventLogView() }
            #endif
        #if DEBUG
        SettingsDebugRows()
        #endif
    }

    private var eventLogRow: some View {
        #if os(tvOS)
        Button { appState.settings.showsEventLog = true } label: {
            TVSettingsRowLabel(title: "Event Log", value: "\(eventLog.events.count)")
        }
        .buttonStyle(TVMidnightButtonStyle())
        #else
        SettingsRow(
            title: "Event Log",
            subtitle: eventLog.events.isEmpty ? "No events recorded" : eventLog.events.count.counted("event")
        ) {
            Button("View") { appState.settings.showsEventLog = true }
                .buttonStyle(MidnightOutlineButtonStyle())
        }
        #endif
    }
}
