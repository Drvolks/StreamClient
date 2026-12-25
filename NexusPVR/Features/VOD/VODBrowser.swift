//
//  VODBrowser.swift
//  PVR Client
//
//  The movies or series as a wall of posters, and the open title
//

import SwiftUI

#if DISPATCHERPVR
struct VODBrowser: View {
    @ObservedObject var client: PVRClient
    @ObservedObject var appState: AppState
    @StateObject private var viewModel: VODBrowseViewModel
    /// Saved positions, for the Resume / Watched chips on movie posters.
    @State private var progress = VODProgressStore.load()
    @Environment(\.colorScheme) private var colorScheme
    /// The focused poster (its item id) or control (one of the `*FocusKey`s).
    @FocusState private var focusedTarget: String?
    #if os(tvOS)
    @Environment(\.requestSidebarFocus) private var requestSidebarFocus
    @State private var leftEdge = TVLeftEdge<String>()
    /// The poster to return focus to when a title's page closes.
    @State private var lastOpenedItemID: String?
    #endif

    init(client: PVRClient, appState: AppState) {
        self.client = client
        self.appState = appState
        self._viewModel = StateObject(wrappedValue: VODBrowseViewModel(provider: client, kind: appState.vodKind))
    }

    private var kind: VODKind { appState.vodKind }
    private var name: String { kind.title.lowercased() }
    private var selectedItem: VODItem? { appState.selectedVODItem }

    var body: some View {
        PageStack { page }
    }

    private var page: some View {
        VStack(spacing: 0) {
            #if !os(iOS)
            header
            #endif

            ZStack {
                // Stays alive under an open title, so closing it returns to
                // the same scroll position and the pages already loaded.
                index
                    .opacity(selectedItem == nil ? 1 : 0)
                    .allowsHitTesting(selectedItem == nil)
                    .accessibilityHidden(selectedItem != nil)
                    .disabled(selectedItem != nil)
                if let selectedItem {
                    VODDetailView(item: selectedItem, client: client, appState: appState, focus: $focusedTarget)
                        .id(selectedItem.id)
                }
            }
        }
        .accessibilityIdentifier("vod-view")
        #if os(iOS)
        .sidebarMenuToolbar()
        .midnightNavigationTitle(selectedItem?.name ?? kind.title, kicker: navigationKicker)
        #endif
        .background(MidnightGradients.ground(colorScheme))
        .task(id: kind) { await viewModel.show(kind) }
        .onChange(of: viewModel.searchText) { viewModel.searchTextChanged() }
        .onReceive(NotificationCenter.default.publisher(for: .vodProgressDidChange)) { _ in
            progress = VODProgressStore.load()
        }
        #if os(tvOS)
        .onChange(of: selectedItem) { oldItem, newItem in
            if let newItem {
                lastOpenedItemID = newItem.id
            } else if oldItem != nil {
                focusPoster(lastOpenedItemID)
            }
        }
        .onExitCommand {
            // Back closes the open title first, then leaves for the sidebar.
            if selectedItem != nil {
                appState.selectedVODItem = nil
            } else {
                requestSidebarFocus()
            }
        }
        .onMoveCommand { direction in
            // Controls that aren't tracked have nothing beside them, so left
            // always leaves them for the sidebar.
            if leftEdge.isLeaving(direction, focused: focusedTarget) {
                requestSidebarFocus()
            }
        }
        .onChange(of: focusedTarget) { leftEdge.focusChanged() }
        #endif
    }

    private var readout: String {
        let count = kind.countLabel(viewModel.totalCount)
        return viewModel.isFiltered ? "\(count) found" : count
    }

    // MARK: - Headers

    #if os(iOS)
    private var navigationKicker: String {
        selectedItem == nil ? "On Demand · \(readout)" : kind.title
    }
    #endif

    #if !os(iOS)
    @ViewBuilder
    private var header: some View {
        Group {
            if let selectedItem {
                PageHeader(kicker: kind.title, title: selectedItem.name, readout: selectedItem.metaLine) {} trailing: {
                    MidnightButton(title: "All \(name)", systemImage: "chevron.left") {
                        appState.selectedVODItem = nil
                    }
                    .accessibilityIdentifier("vod-back-button")
                }
            } else {
                PageHeader(kicker: "On Demand", title: kind.title, readout: readout) {} trailing: {
                    categoryPicker
                        .focused($focusedTarget, equals: "vod-focus-category")
                    searchField
                }
            }
        }
        #if os(tvOS)
        .focusSection()
        #endif
    }
    #endif

    @ViewBuilder
    private var categoryPicker: some View {
        if !viewModel.categories.isEmpty {
            VODCategoryPicker(
                categories: viewModel.categories, selection: viewModel.selectedCategory,
                onSelect: { category in Task { await viewModel.selectCategory(category) } }
            )
            .equatable()
        }
    }

    #if os(tvOS)
    private var searchField: some View {
        TVSearchButton(prompt: "Search", text: $viewModel.searchText, identifier: "vod-search-field")
            .focused($focusedTarget, equals: "vod-focus-search")
    }

    private func focusPoster(_ id: String?) {
        guard selectedItem == nil else { return }
        let ids = viewModel.items.map(\.id)
        guard let target = id.flatMap({ ids.contains($0) ? $0 : nil }) ?? ids.first else { return }
        DispatchQueue.main.async {
            focusedTarget = target
        }
    }
    #else
    private var searchField: some View {
        #if os(macOS)
        let (width, height): (CGFloat?, CGFloat) = (MacGuideHeaderMetrics.searchWidth, MacGuideHeaderMetrics.searchHeight)
        #else
        let (width, height): (CGFloat?, CGFloat) = (nil, 38)
        #endif
        return MidnightSearchField(
            prompt: "Search \(name)", text: $viewModel.searchText,
            width: width, height: height, identifier: "vod-search-field"
        )
    }
    #endif

    // MARK: - Index

    private var index: some View {
        VStack(spacing: 0) {
            #if os(iOS)
            HStack(spacing: 10) {
                searchField
                categoryPicker
            }
            .padding(.horizontal, 16)
            .padding(.top, Theme.spacingMD)
            #endif
            indexContent
        }
    }

    @ViewBuilder
    private var indexContent: some View {
        if viewModel.isLoading && viewModel.items.isEmpty {
            PageMessage.loading("Loading \(name)...")
                .tvOSFocusableEmptyState()
        } else if let error = viewModel.error, viewModel.items.isEmpty {
            PageMessage.error("Unable to load \(name)", detail: error) {
                Task { await viewModel.reload() }
            }
            .tvOSFocusableEmptyState()
        } else if viewModel.items.isEmpty {
            PageMessage(
                systemImage: kind.symbol,
                title: "No \(name)",
                detail: viewModel.isFiltered
                    ? "Nothing matches the search or category."
                    : "The server has no \(name) on demand."
            )
            .tvOSFocusableEmptyState()
            .accessibilityIdentifier("vod-empty")
        } else {
            grid
        }
    }

    private var grid: some View {
        ScrollView {
            PosterGrid {
                ForEach(viewModel.items) { item in
                    posterCard(item)
                        .onAppear {
                            Task { await viewModel.loadMoreIfNeeded(after: item) }
                        }
                }
            }

            if viewModel.isLoadingMore {
                ProgressView()
                    .padding(.vertical, Theme.spacingLG)
            }
            PageBottomSpacer()
        }
        .accessibilityIdentifier("vod-grid")
        #if os(iOS)
        .refreshable {
            await viewModel.reload()
        }
        #endif
        #if os(tvOS)
        .onAppear {
            if focusedTarget == nil { focusPoster(lastOpenedItemID) }
        }
        .onChange(of: viewModel.items.map(\.id)) { _, ids in
            if !ids.contains(focusedTarget ?? "") { focusPoster(nil) }
        }
        #endif
    }

    private func posterCard(_ item: VODItem) -> some View {
        PosterCard(
            title: item.name,
            meta: item.metaLine,
            posterURL: client.vodImageURL(item.logo?.preferredURLString),
            badge: badge(for: item),
            placeholderSymbol: item.kind.symbol,
            identifier: "vod-card-\(item.name)"
        ) {
            appState.selectedVODItem = item
        }
        .focused($focusedTarget, equals: item.id)
    }

    /// "Resume" or "Watched" on a movie that has been started on this device.
    private func badge(for item: VODItem) -> String? {
        guard item.kind == .movies else { return nil }
        let saved = progress[item.uuid]
            ?? (client.config.isDemoMode ? DemoVODLibrary.seededProgress[item.uuid] : nil)
        return switch saved?.watchState {
        case .resume: "Resume"
        case .watched: "Watched"
        case .new, nil: nil
        }
    }
}
#endif
