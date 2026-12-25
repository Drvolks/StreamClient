//
//  RecordingsHeader.swift
//  PVR Client
//
//  Header of the Recordings page on macOS and tvOS. On macOS it also holds the
//  search field and says what the topic color means.
//

import SwiftUI

#if !os(iOS)
struct RecordingsHeader: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var viewModel: RecordingsViewModel
    /// The recordings listed under it.
    let recordings: [Recording]
    @Binding var searchText: String

    var body: some View {
        if appState.showingRecordingsSeriesList {
            let summaries = viewModel.recordingsSeriesSummaries
            PageHeader(
                kicker: "Recordings",
                title: "Series",
                readout: "\(summaries.count) series · \(summaries.reduce(0) { $0 + $1.unwatchedCount }) unwatched"
            )
        } else if appState.hasSelectedRecordingsSeries {
            seriesHeader(appState.selectedRecordingsSeriesName)
        } else {
            PageHeader(
                kicker: "Recordings",
                title: appState.recordingsFilter == .recording ? "Active" : appState.recordingsFilter.rawValue,
                readout: [
                    recordings.count.counted("recording"),
                    recordings.reduce(Int64(0)) { $0 + ($1.size ?? 0) }.fileSizeText
                ].dotted
            ) {
                #if os(macOS)
                topicsLegend
                #endif
            } trailing: {
                #if os(macOS)
                MidnightSearchField(
                    prompt: "Search recordings",
                    text: $searchText,
                    width: MacGuideHeaderMetrics.searchWidth,
                    height: MacGuideHeaderMetrics.searchHeight,
                    identifier: "recordings-search-field"
                )
                #endif
            }
        }
    }

    private func seriesHeader(_ name: String) -> some View {
        PageHeader(kicker: "Series", title: name, readout: seriesReadout(name)) {} trailing: {
            MidnightButton(title: "All series", systemImage: "chevron.left") {
                appState.showRecordingsSeriesMenu(userInitiated: true)
            }
            .accessibilityIdentifier("series-back-button")

            if appState.canManageRecordings, let recurringId = viewModel.recurringId(ofSeries: name) {
                MidnightButton(title: "Cancel series", isDestructive: true, isBusy: viewModel.isCancellingSeries) {
                    viewModel.cancelSeries(recurringId: recurringId)
                }
                #if os(macOS)
                .help("Stop recording new episodes of this series")
                #endif
            }
        }
        #if os(tvOS)
        .focusSection()
        #endif
    }

    private func seriesReadout(_ name: String) -> String? {
        #if os(macOS)
        viewModel.seriesSummary(named: name)?.counts(showsUnwatched: true, active: "recording now")
        #else
        nil
        #endif
    }

    #if os(macOS)
    private var topicsLegend: some View {
        MacTopicsLegend()
            .fixedSize()
            .help("Recordings outlined in this color match your topics.")
    }
    #endif
}
#endif
