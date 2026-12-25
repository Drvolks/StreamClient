//
//  SearchView.swift
//  NexusPVR
//
//  Search EPG programs by title/description
//

import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @StateObject private var viewModel = SearchViewModel()
    #if os(tvOS)
    @Environment(\.requestSidebarFocus) private var requestSidebarFocus
    #endif

    var body: some View {
        PageStack {
            Group {
                if !epgCache.hasLoaded {
                    PageMessage.loading("Loading EPG data...")
                } else if !viewModel.hasSearched {
                    PageMessage(
                        systemImage: "magnifyingglass",
                        title: "Search EPG Programs",
                        detail: "Search by program title or description"
                    )
                    .tvOSFocusableEmptyState()
                } else if viewModel.results.isEmpty {
                    PageMessage(
                        systemImage: "magnifyingglass",
                        title: "No Matching Programs",
                        detail: "No programs match \"\(viewModel.searchText)\""
                    )
                    .tvOSFocusableEmptyState()
                } else {
                    ProgramResultsList(results: viewModel.results, identifier: "search-results")
                }
            }
            .accessibilityIdentifier("search-view")
            #if os(iOS)
            .sidebarMenuToolbar()
            #elseif os(tvOS)
            .safeAreaInset(edge: .top) {
                tvSearchBar
            }
            #elseif os(macOS)
            .searchable(text: $viewModel.searchText, prompt: "Search programs")
            #endif
        }
        #if os(tvOS)
        .background(.ultraThinMaterial)
        .onMoveCommand { direction in
            if direction == .left { requestSidebarFocus() }
        }
        #else
        .background(Theme.background)
        #endif
        .task {
            viewModel.epgCache = epgCache
            if !appState.searchQuery.isEmpty {
                viewModel.searchText = appState.searchQuery
                viewModel.search()
            }
        }
        .onChange(of: appState.searchQuery) {
            viewModel.searchText = appState.searchQuery
            if !appState.searchQuery.isEmpty {
                viewModel.search()
            }
        }
    }

    #if os(tvOS)
    private var tvSearchBar: some View {
        HStack(spacing: Theme.spacingMD) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textSecondary)
            TextField("Search programs", text: $viewModel.searchText)
                .accessibilityIdentifier("search-view-field")
                .onSubmit {
                    viewModel.search()
                }
        }
        .padding(.horizontal, Theme.spacingXL)
        .padding(.vertical, Theme.spacingMD)
        .background(Theme.surface)
        .onMoveCommand { direction in
            if direction == .up || direction == .left {
                requestSidebarFocus()
            }
        }
    }
    #endif
}

#Preview {
    SearchView()
        .environmentObject(PVRClient())
        .environmentObject(AppState())
        .environmentObject(EPGCache())
        .preferredColorScheme(.dark)
}
