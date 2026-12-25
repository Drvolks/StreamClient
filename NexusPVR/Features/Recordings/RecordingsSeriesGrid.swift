//
//  RecordingsSeriesGrid.swift
//  PVR Client
//
//  Every recorded or scheduled series
//

import SwiftUI

struct RecordingsSeriesGrid: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var viewModel: RecordingsViewModel
    #if os(tvOS)
    @FocusState private var focusedName: String?
    #endif

    var body: some View {
        let summaries = viewModel.recordingsSeriesSummaries
        if summaries.isEmpty {
            PageMessage(systemImage: "tv", title: "No series recordings.")
                .tvOSFocusableEmptyState()
                .accessibilityIdentifier("recordings-series-list-empty")
        } else {
            ScrollView {
                PosterGrid {
                    ForEach(summaries) { summary in
                        SeriesCard(summary: summary, posterURL: viewModel.artworkURL(for: summary)) {
                            appState.selectRecordingsSeries(named: summary.name, userInitiated: true)
                        }
                        #if os(tvOS)
                        .focused($focusedName, equals: summary.name)
                        #endif
                    }
                }
                PageBottomSpacer()
            }
            .accessibilityIdentifier("recordings-series-list")
            #if os(iOS)
            .refreshable { await viewModel.reload() }
            #elseif os(tvOS)
            .keepsFocus(on: summaries.map(\.name), $focusedName)
            #endif
        }
    }
}
