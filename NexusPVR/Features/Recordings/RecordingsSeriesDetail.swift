//
//  RecordingsSeriesDetail.swift
//  PVR Client
//
//  A recorded series: its artwork and counts, then its episodes
//

import SwiftUI

struct RecordingsSeriesDetail: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var viewModel: RecordingsViewModel
    let seriesName: String
    #if os(tvOS)
    @FocusState private var focusedID: Int?
    #endif

    var body: some View {
        let summary = viewModel.seriesSummary(named: seriesName)
        let posterURL = summary.flatMap { viewModel.artworkURL(for: $0) }
        let fanartURL = summary.flatMap { viewModel.artworkURL(for: $0, fanart: true) }
        MidnightList(refresh: viewModel.reload) {
            #if os(iOS)
            MidnightBackButton(title: "All series", identifier: "series-back-button") {
                appState.showRecordingsSeriesMenu(userInitiated: true)
            }
            .padding(.horizontal, 16)
            #endif
            if let summary {
                SeriesHero(summary: summary, posterURL: posterURL, fanartURL: fanartURL)
                    #if os(iOS)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    #elseif os(macOS)
                    .padding(.top, 18)
                    #else
                    .padding(.bottom, Theme.spacingSM)
                    #endif
                section("Recording now", summary.active)
                section("Completed", summary.completed)
                section("Scheduled", summary.scheduled)
            } else {
                emptyMessage
            }
        }
        .id("\(seriesName)-\(posterURL?.absoluteString ?? "")-\(fanartURL?.absoluteString ?? "")")
        #if os(tvOS)
        .keepsFocus(on: summary?.all.map(\.id) ?? [], $focusedID)
        #endif
    }

    @ViewBuilder
    private func section(_ title: String, _ recordings: [Recording]) -> some View {
        if !recordings.isEmpty {
            MidnightListSection(title: title, meta: recordings.count.counted("episode")) {
                ForEach(recordings) { recording in
                    RecordingListRow(viewModel: viewModel, recording: recording, isInSeries: true)
                        #if os(tvOS)
                        .focused($focusedID, equals: recording.id)
                        #endif
                }
            }
        }
    }

    private var emptyMessage: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "arrow.2.squarepath")
                .font(.tvScaled(size: 44))
                .foregroundStyle(Theme.textTertiary)
            Text("No recordings for \(seriesName).")
                .font(.headline)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.spacingXL)
        .tvOSFocusableEmptyState()
        .accessibilityIdentifier("recordings-series-empty")
    }
}
