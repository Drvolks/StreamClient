//
//  ProgramResultsList.swift
//  PVR Client
//
//  Programs to pick from: search results, or a channel's catch-up
//

import SwiftUI

struct ProgramResultsList: View {
    let results: [MatchingProgram]
    let identifier: String

    @State private var programDetail: ProgramDetail?
    /// Changes when a recording does, so every row checks its own again.
    @State private var refreshTrigger = UUID()

    var body: some View {
        list
            .programDetails($programDetail) { refreshTrigger = UUID() }
    }

    #if os(tvOS)
    private var list: some View {
        ScrollView {
            LazyVStack(spacing: Theme.spacingMD) { rows }
                .padding()
        }
    }
    #else
    private var list: some View {
        List { rows.listRowBackground(Theme.surface) }
            .listStyle(.plain)
            .accessibilityIdentifier(identifier)
    }
    #endif

    private var rows: some View {
        ForEach(results) { result in
            SearchResultRow(
                result,
                onRecordingChanged: { refreshTrigger = UUID() },
                onShowDetails: { programDetail = $0 }
            )
            .id("\(result.id)-\(refreshTrigger)")
        }
    }
}
