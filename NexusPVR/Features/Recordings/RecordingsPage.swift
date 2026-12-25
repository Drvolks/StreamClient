//
//  RecordingsPage.swift
//  PVR Client
//
//  The content of RecordingsListView, which hands it the client
//

import SwiftUI

struct RecordingsPage: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var viewModel: RecordingsViewModel
    @State private var searchText = ""
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    init(client: PVRClient) {
        _viewModel = StateObject(wrappedValue: RecordingsViewModel(client: client))
    }

    var body: some View {
        PageStack { page }
    }

    private var page: some View {
        VStack(spacing: 0) {
            #if !os(iOS)
            RecordingsHeader(viewModel: viewModel, recordings: shownRecordings, searchText: $searchText)
            #endif
            content
        }
        .accessibilityIdentifier("recordings-view")
        #if os(iOS)
        .sidebarMenuToolbar()
        .midnightNavigationTitle(navigationTitle, kicker: navigationKicker)
        .toolbar { cancelSeriesItem }
        #endif
        .programDetailPopover(item: $viewModel.selectedRecording) { recording in
            RecordingDetailView(recording: recording)
                .environmentObject(viewModel.client)
                .environmentObject(appState)
        }
        .confirmationDialog(
            "Play Recording",
            isPresented: $viewModel.inProgressRecording.isPresent(),
            presenting: viewModel.inProgressRecording
        ) { recording in
            RecordingInProgressButtons(viewModel: viewModel, recording: recording, appState: appState)
            Button("Cancel", role: .cancel) {}
        } message: { recording in
            Text("\(recording.cleanName) is currently recording.")
        }
        .errorAlert($viewModel.actionError)
        .exitsToSidebar()
        .background(MidnightGradients.ground(colorScheme))
        .task { await loadInitialFilter() }
        .onChange(of: appState.recordingsFilter) {
            viewModel.filter = appState.recordingsFilter
        }
        .onChange(of: viewModel.activeRecordings.count) {
            appState.activeRecordingCount = viewModel.activeRecordings.count
        }
        .onReceive(NotificationCenter.default.publisher(for: .recordingsDidChange)) { _ in
            Task { await viewModel.reload() }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                Task { await viewModel.reload() }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        let hasNothing = viewModel.filteredRecordings.isEmpty
            && !appState.hasSelectedRecordingsSeries
            && viewModel.recordingsSeriesSummaries.isEmpty
        if viewModel.isLoading, hasNothing {
            PageMessage.loading("Loading recordings...")
        } else if let error = viewModel.error, hasNothing {
            PageMessage.error("Unable to load recordings", detail: error) {
                Task { await viewModel.loadRecordings() }
            }
        } else if appState.showingRecordingsSeriesList {
            RecordingsSeriesGrid(viewModel: viewModel)
        } else if appState.hasSelectedRecordingsSeries {
            RecordingsSeriesDetail(viewModel: viewModel, seriesName: appState.selectedRecordingsSeriesName)
        } else if viewModel.filteredRecordings.isEmpty {
            PageMessage(systemImage: "recordingtape", title: "No recordings", detail: viewModel.filter.emptyMessage)
                .tvOSFocusableEmptyState()
                .accessibilityIdentifier("recordings-empty-\(viewModel.filter.rawValue)")
        } else if shownRecordings.isEmpty {
            PageMessage(systemImage: "magnifyingglass", title: "No recordings match \u{201C}\(searchText)\u{201D}.")
        } else {
            RecordingsList(viewModel: viewModel, recordings: shownRecordings)
        }
    }

    /// The current filter's recordings, narrowed by the macOS header's search.
    private var shownRecordings: [Recording] {
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return viewModel.filteredRecordings }
        return viewModel.filteredRecordings.filter { recording in
            [recording.name, recording.subtitle, recording.desc, recording.channel]
                .contains { $0?.lowercased().contains(query) == true }
        }
    }

    /// Opens on what is being recorded, if anything, unless the user picked a
    /// filter.
    private func loadInitialFilter() async {
        if appState.recordingsFilterUserOverride {
            // Before loading, so the page shows the right list meanwhile.
            viewModel.filter = appState.recordingsFilter
        }
        await viewModel.reload()
        if !appState.recordingsFilterUserOverride {
            viewModel.filter = viewModel.hasActiveRecordings ? .recording : .completed
        }
        appState.recordingsFilter = viewModel.filter
        appState.activeRecordingCount = viewModel.activeRecordings.count
    }

    #if os(iOS)
    private var navigationTitle: String {
        if appState.showingRecordingsSeriesList { return "Series" }
        return appState.selectedRecordingsSeriesName.nonEmpty ?? appState.recordingsFilter.rawValue
    }

    /// The accent line over the title: the section, and how much is listed.
    private var navigationKicker: String {
        if appState.showingRecordingsSeriesList {
            return "Recordings · \(viewModel.recordingsSeriesSummaries.count) series"
        }
        if appState.hasSelectedRecordingsSeries { return "Series" }
        return "Recordings · \(viewModel.filteredRecordings.count.counted("recording"))"
    }

    @ToolbarContentBuilder
    private var cancelSeriesItem: some ToolbarContent {
        if appState.canManageRecordings,
           let name = appState.selectedRecordingsSeriesName.nonEmpty,
           let recurringId = viewModel.recurringId(ofSeries: name) {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    viewModel.cancelSeries(recurringId: recurringId)
                } label: {
                    if viewModel.isCancellingSeries {
                        ProgressView()
                    } else {
                        Text("Cancel Series")
                    }
                }
                .disabled(viewModel.isCancellingSeries)
            }
        }
    }
    #endif
}
