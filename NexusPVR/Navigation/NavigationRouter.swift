//
//  NavigationRouter.swift
//  nextpvr-apple-client
//
//  Platform-adaptive navigation
//

import SwiftUI

private let maxSeriesSidebarItems = 5

// MARK: - Sidebar Focus Environment Key

#if os(tvOS)
private struct RequestSidebarFocusKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var requestSidebarFocus: () -> Void {
        get { self[RequestSidebarFocusKey.self] }
        set { self[RequestSidebarFocusKey.self] = newValue }
    }
}
#endif

// MARK: - iOS Sidebar Toggle Environment Key

#if os(iOS)
private struct OpenSidebarKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var openSidebar: () -> Void {
        get { self[OpenSidebarKey.self] }
        set { self[OpenSidebarKey.self] = newValue }
    }
}

/// ViewModifier that injects the sidebar menu button into a NavigationStack toolbar
struct SidebarMenuToolbar: ViewModifier {
    @Environment(\.openSidebar) private var openSidebar
    @EnvironmentObject private var appState: AppState

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            openSidebar()
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal")
                            .overlay(alignment: .topTrailing) {
                                sidebarButtonBadge
                            }
                    }
                    .accessibilityIdentifier("nav-expand-button")
                }
            }
    }

    @ViewBuilder
    private var sidebarButtonBadge: some View {
        let hasRecordingBadge = appState.recordingsHasActive
        #if DISPATCHERPVR
        let hasStatsBadge = appState.activeStreamCount > 0 || appState.hasM3UErrors
        #else
        let hasStatsBadge = false
        #endif
        if hasRecordingBadge || hasStatsBadge {
            Circle()
                .fill(Theme.recording)
                .frame(width: 10, height: 10)
                .offset(x: 2, y: -2)
        }
    }
}

extension View {
    func sidebarMenuToolbar() -> some View {
        modifier(SidebarMenuToolbar())
    }
}
#endif

struct NavigationRouter: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var client: PVRClient

    var body: some View {
        Group {
            #if os(macOS)
            MacOSNavigation()
            #elseif os(tvOS)
            TVOSNavigation()
            #else
            IOSNavigation()
            #endif
        }
        .task {
            #if !TOPSHELF_EXTENSION
            if appState.showsRecordings {
                await appState.refreshRecordingsSidebarData(client: client)
                appState.startRecordingsActivityPolling(client: client)
            }
            #endif
            #if DISPATCHERPVR
            if appState.userLevel >= 1 {
                appState.startStreamCountPolling(client: client)
                appState.startEnvironmentSettingsRefresh(client: client)
            }
            #endif
        }
        #if DISPATCHERPVR
        .task {
            await appState.refreshVODAvailability(client: client)
        }
        .task {
            // Positions kept in the server's app data (#199): pick up what
            // other devices saved, then send each new save shortly after.
            client.positionSync.start()
            await client.positionSync.syncNow()
        }
        #endif
        .onChange(of: appState.userLevel) { level in
            #if DISPATCHERPVR
            // The level arrives once sign-in settles; ask again in case the
            // first request went out before it.
            Task { await appState.refreshVODAvailability(client: client) }
            #endif
            guard level >= 1 else {
                #if !TOPSHELF_EXTENSION
                appState.stopRecordingsActivityPolling()
                appState.activeRecordingCount = 0
                appState.recordingsSeriesItems = []
                appState.recordingsSeriesIsLoading = false
                #endif
                #if DISPATCHERPVR
                appState.stopStreamCountPolling()
                appState.activeStreamCount = 0
                appState.hasM3UErrors = false
                appState.stopEnvironmentSettingsRefresh()
                appState.environmentSettings = nil
                #endif
                return
            }
            #if !TOPSHELF_EXTENSION
            if !appState.hideRecordings {
                Task { await appState.refreshRecordingsSidebarData(client: client) }
                appState.startRecordingsActivityPolling(client: client)
            }
            #endif
            #if DISPATCHERPVR
            appState.startStreamCountPolling(client: client)
            appState.startEnvironmentSettingsRefresh(client: client)
            #endif
        }
        .onChange(of: appState.hideRecordings) { hidden in
            #if !TOPSHELF_EXTENSION
            if hidden {
                appState.stopRecordingsActivityPolling()
                appState.activeRecordingCount = 0
                appState.recordingsSeriesItems = []
                appState.recordingsSeriesIsLoading = false
            } else if appState.userLevel >= 1 {
                Task { await appState.refreshRecordingsSidebarData(client: client) }
                appState.startRecordingsActivityPolling(client: client)
            }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidSync)) { _ in
            // Keep the hide-recordings gate in sync when preferences change
            // from Settings or from another device via iCloud.
            let prefs = UserPreferences.load()
            if appState.hideRecordings != prefs.hideRecordings {
                appState.hideRecordings = prefs.hideRecordings
            }
            // Topics edited on another device, through iCloud or the server.
            if appState.topicKeywords != prefs.keywords {
                appState.topicKeywords = prefs.keywords
            }
        }
        .onDisappear {
            #if !TOPSHELF_EXTENSION
            appState.stopRecordingsActivityPolling()
            #endif
            #if DISPATCHERPVR
            appState.stopStreamCountPolling()
            #endif
        }
        #if !TOPSHELF_EXTENSION
        .onReceive(NotificationCenter.default.publisher(for: .recordingsDidChange)) { _ in
            Task { await appState.refreshRecordingsSidebarData(client: client) }
        }
        #endif
    }
}

// MARK: - iOS/iPadOS Navigation

#if os(iOS)
struct IOSNavigation: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var epgCache: EPGCache
    @StateObject private var guideViewModel = GuideViewModel()

    /// `--demo-mode --demo-sidebar` starts with the menu open (screenshots).
    @State private var isSidebarOpen = ProcessInfo.processInfo.arguments.contains("--demo-mode")
        && ProcessInfo.processInfo.arguments.contains("--demo-sidebar")
    @State private var searchText = ""
    @State private var showSearchDropdown = false
    @State private var channelMatchCount = 0
    @State private var programMatchCount = 0
    @State private var matchingGroups: [ChannelGroup] = []
    @State private var searchDebounceTask: Task<Void, Never>?
    @State private var lastSearchedText = ""
    @FocusState private var isSearchFocused: Bool

    /// The window's safe area as the menu uses it. Kept in state so the menu
    /// follows a turn from one landscape to the other, which changes neither
    /// the size class nor anything else this view observes (#176).
    @State private var sidebarSafeArea = EdgeInsets()

    private var sidebarWidth: CGFloat {
        320 + sidebarSafeArea.leading
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Tab content — each child has its own NavigationStack.
            // .sidebarMenuToolbar() injects the hamburger button via .toolbar.
            // Apple's toolbar system handles Dynamic Island / safe areas automatically.
            Group {
                switch appState.selectedTab {
                case .guide:
                    NavigationStack {
                        GuideView()
                            .environmentObject(guideViewModel)
                            .sidebarMenuToolbar()
                            .toolbar {
                                ToolbarItem(placement: .principal) {
                                    iOSGuideToolbarContent
                                }
                                if !epgCache.channelProfiles.isEmpty || epgCache.hasPopulatedChannelGroups {
                                    ToolbarItem(placement: .automatic) {
                                        iOSGuideFilterButton
                                    }
                                }
                            }
                            .toolbarBackground(MidnightPalette.railHead, for: .navigationBar)
                            .toolbarBackground(.visible, for: .navigationBar)
                            .navigationBarTitleDisplayMode(.inline)
                    }
                case .channels:
                    ChannelsView()
                case .topics:
                    TopicsView()
                case .calendar:
                    CalendarTabView()
                case .search:
                    SearchView()
                case .recordings:
                    RecordingsListView()
                #if DISPATCHERPVR
                case .vod:
                    VODView()
                #endif
                case .downloads:
                    // Like StatsView, DownloadsView has no NavigationStack of
                    // its own — without one there's no toolbar to hang the
                    // sidebar button on, and the tab becomes a dead end.
                    NavigationStack {
                        DownloadsView()
                            .sidebarMenuToolbar()
                    }
                #if DISPATCHERPVR
                case .stats:
                    // StatsView has no NavigationStack — wrap it
                    NavigationStack {
                        StatsView()
                            .sidebarMenuToolbar()
                    }
                #endif
                case .settings:
                    SettingsView()
                }
            }
            .environment(\.openSidebar, {
                isSidebarOpen = true
            })
            // Notes where the screen is touched, for tap-anchored popovers.
            .background(TouchLocationRecorderInstaller())
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Dismiss search dropdown (below the bar so it doesn't intercept bar taps)
            if showSearchDropdown {
                Color.black.opacity(0.01)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showSearchDropdown = false
                            isSearchFocused = false
                        }
                    }
            }

            // Floating bottom bar: search / topic picker / recordings filter
            if !appState.isBottomBarHidden || appState.selectedTab != .guide {
                VStack(spacing: 6) {
                    if showSearchDropdown {
                        searchDropdown
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                            .padding(.horizontal, Theme.spacingMD)
                    }

                    HStack(spacing: 10) {
                        if appState.selectedTab == .guide || appState.selectedTab == .search {
                            searchBar
                                .transition(.asymmetric(
                                    insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .trailing).combined(with: .opacity)
                                ))
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Theme.spacingMD)
                }
                .padding(.bottom, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: showSearchDropdown)
            }
        }
        .background(Theme.background)
        .overlay {
            if isSidebarOpen {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            isSidebarOpen = false
                        }
                    }
                    .transition(.opacity)
            }
        }
        .onAppear { sidebarSafeArea = Self.windowSafeArea }
        .onChange(of: isSidebarOpen) { sidebarSafeArea = Self.windowSafeArea }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            // The notification arrives before the interface has turned.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                sidebarSafeArea = Self.windowSafeArea
            }
        }
        .overlay(alignment: .leading) {
            HStack(spacing: 0) {
                sidebarInner(safeArea: sidebarSafeArea)
                    .frame(width: sidebarWidth)
                    .background(Theme.surface)
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 0,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: Theme.cornerRadiusLG,
                            topTrailingRadius: Theme.cornerRadiusLG
                        )
                    )
                    .shadow(color: .black.opacity(0.3), radius: 20, x: 5, y: 0)
                Spacer()
            }
            .offset(x: isSidebarOpen ? 0 : -sidebarWidth - 20)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isSidebarOpen)
            .ignoresSafeArea()
        }
        .gesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if !isSidebarOpen && value.startLocation.x < 30 && value.translation.width > 60 {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            isSidebarOpen = true
                        }
                    }
                    if isSidebarOpen && value.translation.width < -60 {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            isSidebarOpen = false
                        }
                    }
                }
        )
        .fullScreenCover(isPresented: $appState.isShowingPlayer) {
            if let url = appState.currentlyPlayingURL, let playback = appState.currentlyPlayingID {
                PlayerView(
                    playback: playback,
                    url: url,
                    title: appState.currentlyPlayingTitle ?? "",
                    recordingId: appState.currentlyPlayingRecordingId,
                    downloadId: appState.currentlyPlayingDownloadId,
                    resumePosition: appState.currentlyPlayingResumePosition,
                    isRecordingInProgress: appState.currentlyPlayingIsRecordingInProgress,
                    recordingStartTime: appState.currentlyPlayingRecordingStartTime,
                    catchupSessionId: appState.currentlyPlayingCatchupSessionId,
                    catchupProgram: appState.currentlyPlayingCatchupProgram,
                    vodId: appState.currentlyPlayingVODId
                )
                .id(playback)
                .statusBarHidden()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .restoreFromPiP)) { _ in
            appState.isShowingPlayer = true
        }
        .onAppear {
            appState.topicKeywords = UserPreferences.load().keywords
        }
        .onChange(of: searchText) { newValue in
            searchDebounceTask?.cancel()
            if appState.selectedTab == .search {
                if newValue.isEmpty {
                    // Cleared search — go back to guide
                    appState.searchQuery = ""
                    appState.selectedTab = .guide
                } else {
                    Task { appState.searchQuery = newValue }
                }
                showSearchDropdown = false
                return
            }
            if newValue.count < 2 {
                showSearchDropdown = false
                channelMatchCount = 0
                programMatchCount = 0
                matchingGroups = []
                lastSearchedText = ""
                return
            }
            guard newValue != lastSearchedText else { return }
            searchDebounceTask = Task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                let channels = epgCache.filteredChannels(matching: newValue).count
                let programs = await epgCache.searchProgramsCount(query: newValue)
                guard !Task.isCancelled else { return }
                channelMatchCount = channels
                programMatchCount = programs
                matchingGroups = epgCache.channelGroups(matching: newValue)
                lastSearchedText = newValue
                withAnimation(.easeInOut(duration: 0.2)) {
                    showSearchDropdown = true
                }
            }
        }
        .onChange(of: appState.selectedTab) {
            withAnimation(.easeInOut(duration: 0.2)) {
                showSearchDropdown = false
                appState.isBottomBarHidden = false
            }
            // Reset editor flag when leaving topics
        }
        .background {
            Button("") {
                if appState.selectedTab == .guide || appState.selectedTab == .search {
                    isSearchFocused = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
                    }
                }
            }
            .keyboardShortcut("f", modifiers: .command)
            .hidden()
        }
    }

    // MARK: - Guide Toolbar Content

    private var iOSGuideToolbarContent: some View {
        HStack(spacing: 6) {
            Button {
                guideViewModel.previousDay()
                Task { await guideViewModel.navigateToDate(using: client) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(guideViewModel.canGoToPreviousDay ? Theme.accent : Theme.textTertiary)
            }
            .disabled(!guideViewModel.canGoToPreviousDay)

            Text(guideViewModel.selectedDate, format: .dateTime.month(.abbreviated).day())
                .font(.archivo(15, .extraBold))
                .textCase(.uppercase)
                .foregroundStyle(MidnightPalette.ink)

            Button {
                guideViewModel.nextDay()
                Task { await guideViewModel.navigateToDate(using: client) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }

            #if DISPATCHERPVR
            // Catch-up (#119) lets the guide browse into the past on iOS, so
            // offer a quick way back once the user has navigated away.
            if !guideViewModel.isOnToday {
                Button("Today") {
                    guideViewModel.scrollToNow()
                    Task { await guideViewModel.navigateToDate(using: client) }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
            }
            #endif
        }
    }

    /// Its own toolbar item, like the Channels page's, so the system gives
    /// it the same glass button.
    private var iOSGuideFilterButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) {
                guideViewModel.showFilters.toggle()
            }
        } label: {
            Image(systemName: guideViewModel.hasActiveFilters
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(guideViewModel.hasActiveFilters ? Theme.accent : Theme.textPrimary)
                .frame(width: 32, height: 32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(guideViewModel.showFilters ? "Hide filters" : "Show filters")
    }

    // MARK: - Window Safe Area (read from UIKit)

    private static var windowSafeArea: EdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.flatMap(\.windows).first
        guard let insets = window?.safeAreaInsets else { return EdgeInsets() }
        // Sideways, only the Dynamic Island's side needs clearing (#176).
        let island = IslandInsets.current
        return EdgeInsets(top: insets.top, leading: island.left, bottom: insets.bottom, trailing: island.right)
    }

    // MARK: - Sidebar Content

    private func sidebarInner(safeArea: EdgeInsets) -> some View {
        return VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Menu")
                    .midnightDisplay(20)
                    .foregroundStyle(MidnightPalette.ink)
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        isSidebarOpen = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 32, height: 32)
                }
            }
            .padding(.horizontal, Theme.spacingLG)
            .padding(.top, max(safeArea.top, Theme.spacingMD))
            .padding(.leading, safeArea.leading)
            .padding(.bottom, Theme.spacingMD)

            Divider().overlay(Theme.surfaceHighlight)

            // Tab items
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Tab.iOSTabs(userLevel: appState.userLevel, hideRecordings: appState.hideRecordings, showsVOD: appState.showsVOD)) { tab in
                        if tab == .recordings {
                            // Recordings header (non-tappable)
                            sidebarRow(
                                icon: tab.icon,
                                label: tab.label,
                                isSelected: false,
                                badge: { EmptyView() }
                            )
                            .foregroundStyle(Theme.textSecondary)

                            // Sub-items
                            if appState.recordingsHasActive {
                                sidebarSubRow(label: "Active (\(appState.activeRecordingCount))", filter: .recording)
                            }
                            sidebarSubRow(label: "Completed", filter: .completed)
                            sidebarSubRow(label: "Scheduled", filter: .scheduled)
                            sidebarShowMoreSubRow()
                        } else if tab.isVOD {
                            #if DISPATCHERPVR
                            // On Demand header (non-tappable), then what the server offers
                            sidebarRow(
                                icon: tab.icon,
                                label: tab.label,
                                isSelected: false,
                                badge: { EmptyView() }
                            )
                            .foregroundStyle(Theme.textSecondary)

                            ForEach(appState.vodCounts.availableKinds) { kind in
                                sidebarVODSubRow(kind)
                            }
                            #endif
                        } else if tab == .topics {
                            // Topics header — topics are managed in Settings
                            Button {
                                appState.requestedSettingsCategory = .topics
                                appState.selectedTab = .settings
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    isSidebarOpen = false
                                }
                            } label: {
                                sidebarRow(
                                    icon: tab.icon,
                                    label: tab.label,
                                    isSelected: false,
                                    badge: { EmptyView() }
                                )
                            }
                            .accessibilityIdentifier("tab-\(tab.rawValue)")

                            // Sub-item per keyword
                            ForEach(appState.topicKeywords, id: \.self) { keyword in
                                sidebarTopicSubRow(keyword: keyword)
                            }
                        } else if tab == .guide {
                            // Guide header (tappable) + optional group sub-items
                            Button {
                                appState.guideGroupFilter = nil
                                appState.guideChannelFilter = ""
                                appState.guideProfileFilter = nil
                                appState.selectedTab = .guide
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    isSidebarOpen = false
                                }
                            } label: {
                                sidebarRow(
                                    icon: tab.icon,
                                    label: tab.label,
                                    isSelected: appState.selectedTab == .guide,
                                    badge: { sidebarTabBadge(for: tab) }
                                )
                            }
                            .accessibilityIdentifier("tab-\(tab.rawValue)")

                            // Group sub-items (#158: NextPVR has groups too)
                            let prefs = UserPreferences.load()
                            if prefs.guideShowGroupsInSidebar {
                                let populatedGroups = epgCache.populatedChannelGroups
                                ForEach(populatedGroups.filter { prefs.guideGroupIds.isEmpty || prefs.guideGroupIds.contains($0.id) }) { group in
                                    sidebarGuideGroupSubRow(group: group)
                                }
                            }
                            // Profile sub-items (Dispatcharr only)
                            #if DISPATCHERPVR
                            if prefs.guideShowProfilesInSidebar {
                                let populatedProfiles = epgCache.channelProfiles.filter { profile in
                                    epgCache.guideSidebarChannels.contains { profile.channels.contains($0.id) }
                                }
                                ForEach(populatedProfiles.filter { prefs.guideProfileIds.isEmpty || prefs.guideProfileIds.contains($0.id) }) { profile in
                                    sidebarGuideProfileSubRow(profile: profile)
                                }
                            }
                            #endif
                        } else if tab == .channels {
                            // Channels header (tappable) + optional group sub-items.
                            // Mirrors the guide's sidebar sub-menu UX but reuses the
                            // same group/profile filter state and the existing
                            // `guideShowGroupsInSidebar` / `guideShowProfilesInSidebar`
                            // preferences — no new settings are required (issue #105).
                            Button {
                                appState.guideGroupFilter = nil
                                appState.guideChannelFilter = ""
                                appState.guideProfileFilter = nil
                                appState.selectedTab = .channels
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    isSidebarOpen = false
                                }
                            } label: {
                                sidebarRow(
                                    icon: tab.icon,
                                    label: tab.label,
                                    isSelected: appState.selectedTab == .channels,
                                    badge: { sidebarTabBadge(for: tab) }
                                )
                            }
                            .accessibilityIdentifier("tab-\(tab.rawValue)")

                            // Group sub-items (#158: NextPVR has groups too)
                            let prefs = UserPreferences.load()
                            if prefs.guideShowGroupsInSidebar {
                                let populatedGroups = epgCache.populatedChannelGroups
                                ForEach(populatedGroups.filter { prefs.guideGroupIds.isEmpty || prefs.guideGroupIds.contains($0.id) }) { group in
                                    sidebarChannelGroupSubRow(group: group)
                                }
                            }
                            // Profile sub-items (Dispatcharr only)
                            #if DISPATCHERPVR
                            if prefs.guideShowProfilesInSidebar {
                                let populatedProfiles = epgCache.channelProfiles.filter { profile in
                                    epgCache.guideSidebarChannels.contains { profile.channels.contains($0.id) }
                                }
                                ForEach(populatedProfiles.filter { prefs.guideProfileIds.isEmpty || prefs.guideProfileIds.contains($0.id) }) { profile in
                                    sidebarChannelProfileSubRow(profile: profile)
                                }
                            }
                            #endif
                        } else {
                            Button {
                                appState.selectedTab = tab
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    isSidebarOpen = false
                                }
                            } label: {
                                sidebarRow(
                                    icon: tab.icon,
                                    label: tab.label,
                                    isSelected: appState.selectedTab == tab,
                                    badge: { sidebarTabBadge(for: tab) }
                                )
                            }
                            .accessibilityIdentifier("tab-\(tab.rawValue)")
                        }
                    }
                }
                .padding(.vertical, Theme.spacingSM)
                .padding(.horizontal, Theme.spacingSM)
                .padding(.leading, safeArea.leading)
            }

            Spacer()
        }
        .padding(.bottom, safeArea.bottom)
    }

    // MARK: - Sidebar Tab Badge

    // MARK: - Sidebar Row Helpers

    private func sidebarRow<Badge: View>(icon: String, label: String, isSelected: Bool, @ViewBuilder badge: () -> Badge) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .frame(width: 28)
            Text(label)
                .font(.archivo(16, .extraBold))
            Spacer()
            badge()
        }
        .foregroundStyle(MidnightPalette.ink)
        .padding(.horizontal, Theme.spacingLG)
        .padding(.vertical, 14)
        .background(isSelected ? MidnightPalette.cellRest : Color.clear)
        .overlay(alignment: .leading) {
            if isSelected {
                Rectangle().fill(MidnightPalette.accent).frame(width: 4)
            }
        }
    }

    private func sidebarSubRow(label: String, filter: RecordingsFilter) -> some View {
        let isSelected = appState.selectedTab == .recordings &&
            !appState.hasSelectedRecordingsSeries &&
            !appState.showingRecordingsSeriesList &&
            appState.recordingsFilter == filter
        return Button {
            appState.setRecordingsFilter(filter, userInitiated: true)
            appState.selectedTab = .recordings
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28) // indent to align with parent icon
                Text(label)
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("recordings-filter-\(filter.rawValue)")
    }

    private func sidebarSeriesSubRow(_ series: RecordingsSeriesItem) -> some View {
        let isSelected = appState.selectedTab == .recordings && appState.selectedRecordingsSeriesName == series.name
        return Button {
            appState.selectRecordingsSeries(named: series.name, userInitiated: true)
            appState.selectedTab = .recordings
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28)
                Text("\(series.name) (\(series.count))")
                    .font(.archivo(14, .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("recordings-series-\(series.name)")
    }

    private func sidebarShowMoreSubRow() -> some View {
        let isSelected = appState.selectedTab == .recordings &&
            (appState.showingRecordingsSeriesList || appState.hasSelectedRecordingsSeries)
        return Button {
            appState.showRecordingsSeriesMenu(userInitiated: true)
            appState.selectedTab = .recordings
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28)
                Text("Series")
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("recordings-series-menu")
    }

    #if DISPATCHERPVR
    private func sidebarVODSubRow(_ kind: VODKind) -> some View {
        let isSelected = appState.selectedTab == .vod && appState.vodKind == kind
        return Button {
            appState.showVOD(kind)
            appState.selectedTab = .vod
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28)
                Text(kind.title)
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("vod-kind-\(kind.rawValue)")
    }
    #endif

    private func sidebarStaticSubRow(label: String) -> some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: 28)
            Text(label)
                .font(.archivo(14, .semibold))
                .foregroundStyle(Theme.textTertiary)
            Spacer()
        }
        .padding(.horizontal, Theme.spacingLG)
        .padding(.leading, Theme.spacingSM)
        .padding(.vertical, 10)
    }

    private func sidebarTopicSubRow(keyword: String) -> some View {
        let isSelected = appState.selectedTab == .topics && appState.selectedTopicKeyword == keyword
        return Button {
            appState.selectedTopicKeyword = keyword
            appState.selectedTab = .topics
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28)
                Text(keyword)
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("topic-keyword-\(keyword)")
    }

    private func sidebarGuideGroupSubRow(group: ChannelGroup) -> some View {
        let isSelected = appState.selectedTab == .guide && appState.guideGroupFilter == group.id
        return Button {
            appState.guideGroupFilter = group.id
            appState.guideChannelFilter = ""
            appState.guideProfileFilter = nil
            appState.selectedTab = .guide
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28)
                Text(group.name)
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("guide-group-\(group.id)")
    }

    #if DISPATCHERPVR
    private func sidebarGuideProfileSubRow(profile: ChannelProfile) -> some View {
        let isSelected = appState.selectedTab == .guide && appState.guideProfileFilter == profile.id
        return Button {
            appState.guideProfileFilter = profile.id
            appState.guideGroupFilter = nil
            appState.guideChannelFilter = ""
            appState.selectedTab = .guide
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28)
                Text(profile.name)
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("guide-profile-\(profile.id)")
    }
    #endif

    private func sidebarChannelGroupSubRow(group: ChannelGroup) -> some View {
        let isSelected = appState.selectedTab == .channels && appState.guideGroupFilter == group.id
        return Button {
            appState.guideGroupFilter = group.id
            appState.guideChannelFilter = ""
            appState.guideProfileFilter = nil
            appState.selectedTab = .channels
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28)
                Text(group.name)
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("channel-group-\(group.id)")
    }

    #if DISPATCHERPVR
    private func sidebarChannelProfileSubRow(profile: ChannelProfile) -> some View {
        let isSelected = appState.selectedTab == .channels && appState.guideProfileFilter == profile.id
        return Button {
            appState.guideProfileFilter = profile.id
            appState.guideGroupFilter = nil
            appState.guideChannelFilter = ""
            appState.selectedTab = .channels
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isSidebarOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                Color.clear.frame(width: 28)
                Text(profile.name)
                    .font(.archivo(14, .semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? MidnightPalette.ink : MidnightPalette.inkSoft)
            .padding(.horizontal, Theme.spacingLG)
            .padding(.leading, Theme.spacingSM)
            .padding(.vertical, 10)
            .background(isSelected ? MidnightPalette.cellRest : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(MidnightPalette.accent).frame(width: 4)
                }
            }
        }
        .accessibilityIdentifier("channel-profile-\(profile.id)")
    }
    #endif

    @ViewBuilder
    private func sidebarTabBadge(for tab: Tab) -> some View {
        if tab == .recordings && appState.recordingsHasActive {
            Circle()
                .fill(Theme.recording)
                .frame(width: 10, height: 10)
        }
        if tab == .downloads, appState.activeDownloadCount > 0 {
            Text("\(appState.activeDownloadCount)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.textOnAccent)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Theme.accent)
                .accessibilityIdentifier("downloads-active-badge")
        }
        #if DISPATCHERPVR
        if tab == .stats {
            HStack(spacing: 4) {
                if appState.hasM3UErrors {
                    Circle()
                        .fill(Theme.error)
                        .frame(width: 10, height: 10)
                }
                if appState.activeStreamCount > 0 {
                    Text("\(appState.activeStreamCount)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.textOnAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.accent)
                }
            }
        }
        #endif
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)

            // Brighter than the default prompt, which fades into the glass.
            TextField("Search...", text: $searchText, prompt: Text("Search...").foregroundStyle(Theme.textSecondary))
                .font(.archivo(14, .semibold))
                .textFieldStyle(.plain)
                .accessibilityIdentifier("global-search-field")
                .focused($isSearchFocused)
                .submitLabel(.search)
                .onSubmit {
                    if searchText.count >= 2 {
                        appState.searchQuery = searchText
                        appState.selectedTab = .search
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showSearchDropdown = false
                            isSearchFocused = false
                        }
                    }
                }

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    showSearchDropdown = false
                    isSearchFocused = false
                    appState.guideChannelFilter = ""
                    appState.guideGroupFilter = nil
                    appState.guideProfileFilter = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .midnightFloatingGlass(in: Capsule(), interactive: true)
    }

    // MARK: - Search Dropdown

    private var searchDropdown: some View {
        VStack(spacing: 0) {
            Button {
                searchDebounceTask?.cancel()
                lastSearchedText = searchText
                appState.guideGroupFilter = nil
                appState.guideProfileFilter = nil
                appState.guideChannelFilter = searchText
                appState.selectedTab = .guide
                showSearchDropdown = false
                isSearchFocused = false
            } label: {
                HStack {
                    Image(systemName: "tv")
                        .foregroundStyle(Theme.accent)
                        .frame(width: 24)
                    Text("Channels")
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("(\(channelMatchCount))")
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, Theme.spacingMD)
                .padding(.vertical, 12)
            }
            .disabled(channelMatchCount == 0)

            if !matchingGroups.isEmpty {
                Divider().overlay(Theme.surfaceHighlight)

                ForEach(matchingGroups) { group in
                    Button {
                        searchDebounceTask?.cancel()
                        lastSearchedText = searchText
                        appState.guideChannelFilter = ""
                        appState.guideGroupFilter = group.id
                        appState.guideProfileFilter = nil
                        appState.selectedTab = .guide
                        showSearchDropdown = false
                        isSearchFocused = false
                    } label: {
                        HStack {
                            Image(systemName: "folder")
                                .foregroundStyle(Theme.accent)
                                .frame(width: 24)
                            Text(group.name)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text("Group")
                                .font(.caption)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .padding(.horizontal, Theme.spacingMD)
                        .padding(.vertical, 12)
                    }
                }
            }

            Divider().overlay(Theme.surfaceHighlight)

            Button {
                searchDebounceTask?.cancel()
                lastSearchedText = searchText
                appState.searchQuery = searchText
                appState.selectedTab = .search
                showSearchDropdown = false
                isSearchFocused = false
            } label: {
                HStack {
                    Image(systemName: "film")
                        .foregroundStyle(Theme.accent)
                        .frame(width: 24)
                    Text("Programs")
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("(\(programMatchCount))")
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, Theme.spacingMD)
                .padding(.vertical, 12)
            }
            .disabled(programMatchCount == 0)
        }
        .midnightFloatingGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
#endif

// MARK: - tvOS Navigation

#if os(tvOS)
struct TVOSNavigation: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var epgCache: EPGCache
    @ObservedObject private var detailCoverGate = TVDetailCoverGate.shared
    @State private var sidebarEnabled = true
    @State private var guideSidebarPreferences = UserPreferences.load()

    /// Channel profiles are a Dispatcharr concept, so the profile half of the
    /// guide/channels sub-menus is compiled out of the NextPVR build (#158).
    private var guideSidebarShowsProfiles: Bool {
        #if DISPATCHERPVR
        return guideSidebarPreferences.guideShowProfilesInSidebar
        #else
        return false
        #endif
    }
    @FocusState private var focusedItem: TVSidebarItem?

    private let sidebarWidth: CGFloat = 440

    var body: some View {
        HStack(spacing: 0) {
            // Persistent left sidebar — hidden when content has focus
            if sidebarEnabled {
                tvOSSidebar
                    .frame(width: sidebarWidth)
                    .disabled(!sidebarEnabled)
                    .focusSection()
                    .transition(.move(edge: .leading))
            }

            // Main content
            Group {
                switch appState.selectedTab {
                case .guide:
                    GuideView(onRequestNavBarFocus: { focusSidebar() })
                case .channels:
                    ChannelsView()
                case .recordings:
                    RecordingsListView()
                #if DISPATCHERPVR
                case .vod:
                    VODView()
                #endif
                case .topics, .calendar:
                    TopicsView()
                case .search:
                    SearchView()
                #if DISPATCHERPVR
                case .stats:
                    StatsView()
                #endif
                case .settings:
                    SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.requestSidebarFocus, focusSidebar)
        }
        .animation(.easeInOut(duration: 0.25), value: sidebarEnabled)
        .background(.ultraThinMaterial)
        .onExitCommand(perform: rootExitHandler)
        .onAppear {
            focusedItem = preferredSidebarFocusItem()
            appState.topicKeywords = UserPreferences.load().keywords
            guideSidebarPreferences = UserPreferences.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidSync)) { _ in
            guideSidebarPreferences = UserPreferences.load()
        }
        .onChange(of: focusedItem) { _, newItem in
            if newItem == nil {
                // When sidebar loses focus, disable it so content can receive focus
                sidebarEnabled = false
                if appState.selectedTab == .channels {
                    appState.tvosChannelsFocusFirstRequest += 1
                }
            }
        }
        .onChange(of: appState.selectedTab) { _, newTab in
            if newTab != .settings {
                appState.tvosBlocksSidebarExitCommand = false
                appState.tvosSettingsHasPopup = false
                appState.tvosSettingsShowingEventLog = false
                appState.tvosSettingsShowingCategory = false
            }
        }
        .fullScreenCover(isPresented: playerCoverBinding) {
             if let url = appState.currentlyPlayingURL, let playback = appState.currentlyPlayingID {
                PlayerView(
                    playback: playback,
                    url: url,
                    title: appState.currentlyPlayingTitle ?? "",
                    recordingId: appState.currentlyPlayingRecordingId,
                    downloadId: appState.currentlyPlayingDownloadId,
                    resumePosition: appState.currentlyPlayingResumePosition,
                    isRecordingInProgress: appState.currentlyPlayingIsRecordingInProgress,
                    recordingStartTime: appState.currentlyPlayingRecordingStartTime,
                    catchupSessionId: appState.currentlyPlayingCatchupSessionId,
                    catchupProgram: appState.currentlyPlayingCatchupProgram,
                    vodId: appState.currentlyPlayingVODId
                )
                .id(playback)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .restoreFromPiP)) { _ in
            appState.isShowingPlayer = true
        }
    }

    /// The player cover's binding. It stays false while a detail page is on
    /// screen (`TVDetailCoverGate`): a detail page starts playback and then
    /// dismisses itself, and a player presented before that dismissal was
    /// torn down with it. SwiftUI writes `false` here only when the cover is
    /// dismissed by the system rather than by `stopPlayback()`; that goes into
    /// the playback session log.
    private var playerCoverBinding: Binding<Bool> {
        Binding(
            get: { appState.isShowingPlayer && !detailCoverGate.hasOpenCover },
            set: { isShowing in
                if !isShowing, appState.isShowingPlayer {
                    Dependencies.activePlayerSession.player?.recordAppEvent("Player cover dismissed by the system")
                }
                appState.isShowingPlayer = isShowing
            }
        )
    }

    private var rootExitAction: TVRootExitAction {
        TVRootExitAction.resolve(
            selectedTab: appState.selectedTab,
            sidebarHasFocus: focusedItem != nil,
            settingsHasPopup: appState.tvosSettingsHasPopup,
            settingsShowingEventLog: appState.tvosSettingsShowingEventLog,
            settingsShowingCategory: appState.tvosSettingsShowingCategory,
            blocksSidebarExit: appState.tvosBlocksSidebarExitCommand
        )
    }

    /// A `nil` handler leaves the Back press unhandled so tvOS returns to
    /// the app launcher when the sidebar already has focus (#155).
    private var rootExitHandler: (() -> Void)? {
        if rootExitAction == .exitToSystem { return nil }
        return { handleRootExitCommand() }
    }

    private func handleRootExitCommand() {
        switch rootExitAction {
        case .dismissSettingsPopup:
            appState.tvosSettingsDismissPopupRequest += 1
        case .dismissEventLog:
            appState.tvosSettingsDismissEventLogRequest += 1
        case .closeSettingsCategory:
            appState.tvosSettingsCloseCategoryRequest += 1
        case .focusSidebar:
            focusSidebar()
        case .ignore, .exitToSystem:
            break
        }
    }

    private func focusSidebar() {
        sidebarEnabled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            focusedItem = preferredSidebarFocusItem()
        }
    }

    private func preferredSidebarFocusItem() -> TVSidebarItem {
        switch appState.selectedTab {
        case .recordings:
            if appState.showingRecordingsSeriesList {
                return .recordingsSeriesMore
            }
            if appState.hasSelectedRecordingsSeries {
                if !appState.recordingsSeriesItems.prefix(maxSeriesSidebarItems).contains(where: {
                    $0.name == appState.selectedRecordingsSeriesName
                }) {
                    return .recordingsSeriesMore
                }
                return .recordingsSeries(appState.selectedRecordingsSeriesName)
            }
            // Recordings is rendered as a section (no focusable .tab row), so target a sub-item.
            if appState.recordingsFilter == .recording && !appState.recordingsHasActive {
                return .recordingsFilter(.completed)
            }
            return .recordingsFilter(appState.recordingsFilter)
        #if DISPATCHERPVR
        case .vod:
            // On Demand is a section too; target the listed kind.
            return .vod(appState.vodKind)
        #endif
        case .topics, .calendar:
            if !appState.selectedTopicKeyword.isEmpty,
               appState.topicKeywords.contains(appState.selectedTopicKeyword) {
                return .topicKeyword(appState.selectedTopicKeyword)
            }
            if let first = appState.topicKeywords.first {
                return .topicKeyword(first)
            }
            return .topicManage
        case .guide:
            if guideSidebarPreferences.guideShowGroupsInSidebar || guideSidebarShowsProfiles {
                if let groupId = appState.guideGroupFilter {
                    return .guideGroup(groupId)
                }
                #if DISPATCHERPVR
                if let profileId = appState.guideProfileFilter {
                    return .guideProfile(profileId)
                }
                #endif
                return .guideAll
            }
            return .tab(.guide)
        case .channels:
            if guideSidebarPreferences.guideShowGroupsInSidebar || guideSidebarShowsProfiles {
                if let groupId = appState.guideGroupFilter {
                    return .channelGroup(groupId)
                }
                #if DISPATCHERPVR
                if let profileId = appState.guideProfileFilter {
                    return .channelProfile(profileId)
                }
                #endif
                return .channelAll
            }
            return .tab(.channels)
        default:
            return .tab(appState.selectedTab)
        }
    }

    // MARK: - Sidebar

    private var tvOSSidebar: some View {
        return VStack(alignment: .leading, spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Tab.tvOSTabs(userLevel: appState.userLevel, hideRecordings: appState.hideRecordings, showsVOD: appState.showsVOD)) { tab in
                        if tab == .recordings {
                            tvOSSidebarSection(icon: tab.icon, label: tab.label) {
                                if appState.recordingsHasActive {
                                    Circle()
                                        .fill(Theme.recording)
                                        .frame(width: 10, height: 10)
                                }
                            } content: {
                                if appState.recordingsHasActive {
                                    tvOSSidebarSubRow(
                                        label: "Active (\(appState.activeRecordingCount))",
                                        item: .recordingsFilter(.recording),
                                        isSelected: appState.selectedTab == .recordings &&
                                            !appState.hasSelectedRecordingsSeries &&
                                            !appState.showingRecordingsSeriesList &&
                                            appState.recordingsFilter == .recording
                                    ) {
                                        EmptyView()
                                    }
                                }
                                tvOSSidebarSubRow(
                                    label: "Completed",
                                    item: .recordingsFilter(.completed),
                                    isSelected: appState.selectedTab == .recordings &&
                                        !appState.hasSelectedRecordingsSeries &&
                                        !appState.showingRecordingsSeriesList &&
                                        appState.recordingsFilter == .completed
                                ) { EmptyView() }
                                tvOSSidebarSubRow(
                                    label: "Scheduled",
                                    item: .recordingsFilter(.scheduled),
                                    isSelected: appState.selectedTab == .recordings &&
                                        !appState.hasSelectedRecordingsSeries &&
                                        !appState.showingRecordingsSeriesList &&
                                        appState.recordingsFilter == .scheduled
                                ) { EmptyView() }
                                tvOSSidebarSubRow(
                                    label: "Series",
                                    item: .recordingsSeriesMore,
                                    isSelected: appState.selectedTab == .recordings &&
                                        (appState.showingRecordingsSeriesList || appState.hasSelectedRecordingsSeries)
                                ) { EmptyView() }
                            }
                        } else if tab.isVOD {
                            #if DISPATCHERPVR
                            tvOSSidebarSection(icon: tab.icon, label: tab.label) {
                                EmptyView()
                            } content: {
                                ForEach(appState.vodCounts.availableKinds) { kind in
                                    tvOSSidebarSubRow(
                                        label: kind.title,
                                        item: .vod(kind),
                                        isSelected: appState.selectedTab == .vod && appState.vodKind == kind
                                    ) { EmptyView() }
                                }
                            }
                            #endif
                        } else if tab == .topics {
                            tvOSSidebarSection(icon: tab.icon, label: tab.label) {
                                EmptyView()
                            } content: {
                                ForEach(appState.topicKeywords, id: \.self) { keyword in
                                    tvOSSidebarSubRow(
                                        label: keyword,
                                        item: .topicKeyword(keyword),
                                        isSelected: appState.selectedTab == .topics && appState.selectedTopicKeyword == keyword
                                    ) {
                                        if let count = appState.topicKeywordMatchCounts[keyword] {
                                            Text("\(count)")
                                                .font(.tvSidebarScaled(size: 16, weight: .medium))
                                                .foregroundStyle(Theme.textTertiary)
                                        }
                                    }
                                }
                                // Topics are managed in Settings; with none yet,
                                // this row leads there so the section isn't empty.
                                if appState.topicKeywords.isEmpty {
                                    tvOSSidebarSubRow(
                                        label: "Add topics",
                                        item: .topicManage,
                                        isSelected: false
                                    ) { EmptyView() }
                                }
                            }
                        } else if tab == .guide {
                            if guideSidebarPreferences.guideShowGroupsInSidebar || guideSidebarShowsProfiles {
                                // Guide section with an "All" row plus optional group/profile shortcuts.
                                tvOSSidebarSection(icon: tab.icon, label: tab.label) {
                                    EmptyView()
                                } content: {
                                    tvOSSidebarSubRow(
                                        label: "All Channels",
                                        item: .guideAll,
                                        isSelected: appState.selectedTab == .guide && appState.guideGroupFilter == nil && appState.guideProfileFilter == nil
                                    ) {
                                        EmptyView()
                                    }

                                    if guideSidebarPreferences.guideShowGroupsInSidebar {
                                        let populatedGroups = epgCache.populatedChannelGroups
                                        ForEach(populatedGroups.filter { guideSidebarPreferences.guideGroupIds.isEmpty || guideSidebarPreferences.guideGroupIds.contains($0.id) }) { group in
                                            tvOSSidebarSubRow(
                                                label: group.name,
                                                item: .guideGroup(group.id),
                                                isSelected: appState.selectedTab == .guide && appState.guideGroupFilter == group.id
                                            ) {
                                                EmptyView()
                                            }
                                        }
                                    }

                                    #if DISPATCHERPVR
                                    if guideSidebarPreferences.guideShowProfilesInSidebar {
                                        let populatedProfiles = epgCache.channelProfiles.filter { profile in
                                            epgCache.guideSidebarChannels.contains { profile.channels.contains($0.id) }
                                        }
                                        ForEach(populatedProfiles.filter { guideSidebarPreferences.guideProfileIds.isEmpty || guideSidebarPreferences.guideProfileIds.contains($0.id) }) { profile in
                                            tvOSSidebarSubRow(
                                                label: profile.name,
                                                item: .guideProfile(profile.id),
                                                isSelected: appState.selectedTab == .guide && appState.guideProfileFilter == profile.id
                                            ) {
                                                EmptyView()
                                            }
                                        }
                                    }
                                    #endif
                                }
                            } else {
                                tvOSSidebarRow(
                                    icon: tab.icon,
                                    label: tab.label,
                                    item: .tab(tab),
                                    isSelected: appState.selectedTab == tab,
                                    isCompact: true
                                ) {
                                    appState.guideGroupFilter = nil
                                    appState.guideProfileFilter = nil
                                    appState.guideChannelFilter = ""
                                    appState.selectedTab = tab
                                    sidebarEnabled = false
                                    focusedItem = nil
                                } badge: { tvOSSidebarBadge(for: tab) }
                            }
                        } else if tab == .channels {
                            // Channels section mirrors the guide's sub-menu UX
                            // (issue #105). Reuses the same group/profile filter
                            // state and the existing `guideShowGroupsInSidebar` /
                            // `guideShowProfilesInSidebar` preferences — no new
                            // settings are required.
                            if guideSidebarPreferences.guideShowGroupsInSidebar || guideSidebarShowsProfiles {
                                tvOSSidebarSection(icon: tab.icon, label: tab.label) {
                                    EmptyView()
                                } content: {
                                    tvOSSidebarSubRow(
                                        label: "All Channels",
                                        item: .channelAll,
                                        isSelected: appState.selectedTab == .channels && appState.guideGroupFilter == nil && appState.guideProfileFilter == nil
                                    ) {
                                        EmptyView()
                                    }

                                    if guideSidebarPreferences.guideShowGroupsInSidebar {
                                        let populatedGroups = epgCache.populatedChannelGroups
                                        ForEach(populatedGroups.filter { guideSidebarPreferences.guideGroupIds.isEmpty || guideSidebarPreferences.guideGroupIds.contains($0.id) }) { group in
                                            tvOSSidebarSubRow(
                                                label: group.name,
                                                item: .channelGroup(group.id),
                                                isSelected: appState.selectedTab == .channels && appState.guideGroupFilter == group.id
                                            ) {
                                                EmptyView()
                                            }
                                        }
                                    }

                                    #if DISPATCHERPVR
                                    if guideSidebarPreferences.guideShowProfilesInSidebar {
                                        let populatedProfiles = epgCache.channelProfiles.filter { profile in
                                            epgCache.guideSidebarChannels.contains { profile.channels.contains($0.id) }
                                        }
                                        ForEach(populatedProfiles.filter { guideSidebarPreferences.guideProfileIds.isEmpty || guideSidebarPreferences.guideProfileIds.contains($0.id) }) { profile in
                                            tvOSSidebarSubRow(
                                                label: profile.name,
                                                item: .channelProfile(profile.id),
                                                isSelected: appState.selectedTab == .channels && appState.guideProfileFilter == profile.id
                                            ) {
                                                EmptyView()
                                            }
                                        }
                                    }
                                    #endif
                                }
                            } else {
                                tvOSSidebarRow(
                                    icon: tab.icon,
                                    label: tab.label,
                                    item: .tab(tab),
                                    isSelected: appState.selectedTab == tab,
                                    isCompact: true
                                ) {
                                    appState.guideGroupFilter = nil
                                    appState.guideProfileFilter = nil
                                    appState.guideChannelFilter = ""
                                    appState.selectedTab = tab
                                    sidebarEnabled = false
                                    focusedItem = nil
                                } badge: { tvOSSidebarBadge(for: tab) }
                            }
                        } else {
                            tvOSSidebarRow(
                                icon: tab.icon,
                                label: tab.label,
                                item: .tab(tab),
                                isSelected: appState.selectedTab == tab,
                                isCompact: tab == .guide || tab == .settings
                            ) {
                                appState.selectedTab = tab
                                sidebarEnabled = false
                                focusedItem = nil
                            } badge: { tvOSSidebarBadge(for: tab) }
                        }
                    }
                }
                .padding(.top, 40)
                .padding(.bottom, Theme.spacingXL)
                .padding(.horizontal, 20)
            }
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Theme.surfaceHighlight)
                .frame(width: 1)
        }
        .background(.ultraThinMaterial)
    }

    // MARK: - Sidebar Row Helpers

    private func tvOSSidebarRow<Badge: View>(
        icon: String,
        label: String,
        item: TVSidebarItem,
        isSelected: Bool,
        isCompact: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder badge: () -> Badge
    ) -> some View {
        let indicatorHeight: CGFloat = isCompact ? 22 : 28
        let verticalPadding: CGFloat = isCompact ? 6 : 10
        let labelFont: Font = isCompact ? .tvSidebarCompact : .tvSidebar

        return Button(action: action) {
            HStack(spacing: 14) {
                // Selected indicator
                RoundedRectangle(cornerRadius: Theme.radius(2))
                    .fill(isSelected ? Theme.accent : Color.clear)
                    .frame(width: 4, height: indicatorHeight)

                Image(systemName: icon)
                    .font(.tvSidebarIcon)
                    .frame(width: tvOSSidebarIconColumnWidth, alignment: .center)
                    .foregroundStyle(isSelected ? Theme.accent : .secondary)

                Text(label)
                    .font(labelFont)
                    .lineLimit(1)

                Spacer()
                badge()
            }
            .padding(.trailing, Theme.spacingMD)
            .padding(.vertical, verticalPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.card)
        .focused($focusedItem, equals: item)
        .accessibilityIdentifier(tvOSSidebarIdentifier(for: item))
    }

    /// Width of the sidebar's icon column. Tracks the sidebar
    /// scale so the gutter tightens along with the icons rather than
    /// leaving them floating in a fixed 44pt slot.
    private var tvOSSidebarIconColumnWidth: CGFloat { Theme.scaledSidebarMetric(36) }

    /// Leading indent for sub-rows, which have no icon of their own and
    /// have to line up with the parent row's *text*: 4pt selection
    /// indicator + 14pt stack spacing + the icon column.
    private var tvOSSidebarSubRowIndent: CGFloat { 4 + 14 + tvOSSidebarIconColumnWidth }

    private func tvOSSidebarSection<Badge: View, Content: View>(
        icon: String,
        label: String,
        @ViewBuilder badge: () -> Badge,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let iconFont: Font = icon == "recordingtape" ? .tvSidebarRecordingIcon : .tvSidebarIcon

        return VStack(alignment: .leading, spacing: 0) {
            // Section header — plain HStack, aligned with sidebar rows
            HStack(spacing: 14) {
                // Spacer matching the selected indicator width
                Color.clear
                    .frame(width: 4, height: 1)

                Image(systemName: icon)
                    .font(iconFont)
                    .frame(width: tvOSSidebarIconColumnWidth, alignment: .center)

                Text(label)
                    .font(.tvSidebarSection)

                badge()
            }
            .foregroundStyle(.secondary)
            .padding(.vertical, 10)

            // Sub-items
            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                content()
            }
        }
        .padding(.top, Theme.spacingSM)
        .padding(.bottom, Theme.spacingXS)
    }

    private func tvOSSidebarSubRow<Badge: View>(
        label: String,
        item: TVSidebarItem,
        isSelected: Bool,
        maxLines: Int = 1,
        @ViewBuilder badge: () -> Badge
    ) -> some View {
        Button {
            switch item {
            case .recordingsFilter(let filter):
                appState.setRecordingsFilter(filter, userInitiated: true)
                appState.selectedTab = .recordings
            case .recordingsSeries(let seriesName):
                appState.selectRecordingsSeries(named: seriesName, userInitiated: true)
                appState.selectedTab = .recordings
            case .recordingsSeriesMore:
                appState.showRecordingsSeriesMenu(userInitiated: true)
                appState.selectedTab = .recordings
            case .topicKeyword(let keyword):
                appState.selectedTopicKeyword = keyword
                appState.selectedTab = .topics
            case .topicManage:
                appState.requestedSettingsCategory = .topics
                appState.selectedTab = .settings
            case .guideAll:
                appState.guideGroupFilter = nil
                appState.guideProfileFilter = nil
                appState.guideChannelFilter = ""
                appState.selectedTab = .guide
            case .guideGroup(let groupId):
                appState.guideGroupFilter = groupId
                appState.guideProfileFilter = nil
                appState.guideChannelFilter = ""
                appState.selectedTab = .guide
            #if DISPATCHERPVR
            case .vod(let kind):
                appState.showVOD(kind)
                appState.selectedTab = .vod
            case .guideProfile(let profileId):
                appState.guideProfileFilter = profileId
                appState.guideGroupFilter = nil
                appState.guideChannelFilter = ""
                appState.selectedTab = .guide
            #endif
            case .channelAll:
                appState.guideGroupFilter = nil
                appState.guideProfileFilter = nil
                appState.guideChannelFilter = ""
                appState.selectedTab = .channels
            case .channelGroup(let groupId):
                appState.guideGroupFilter = groupId
                appState.guideProfileFilter = nil
                appState.guideChannelFilter = ""
                appState.selectedTab = .channels
            #if DISPATCHERPVR
            case .channelProfile(let profileId):
                appState.guideProfileFilter = profileId
                appState.guideGroupFilter = nil
                appState.guideChannelFilter = ""
                appState.selectedTab = .channels
            #endif
            default:
                break
            }
            sidebarEnabled = false
            focusedItem = nil
        } label: {
            HStack(spacing: 10) {
                // Selected indicator
                RoundedRectangle(cornerRadius: Theme.radius(2))
                    .fill(isSelected ? Theme.accent : Color.clear)
                    .frame(width: 3, height: 22)

                Text(label)
                    .font(.tvSidebar)
                    .lineLimit(maxLines)
                    .minimumScaleFactor(0.8)
                    .allowsTightening(true)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)

                Spacer()
                badge()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.card)
        // Align with the parent row's text: indicator + spacing + icon column.
        .padding(.leading, tvOSSidebarSubRowIndent)
        .focused($focusedItem, equals: item)
        .accessibilityIdentifier(tvOSSidebarIdentifier(for: item))
    }

    private func tvOSSidebarIdentifier(for item: TVSidebarItem) -> String {
        switch item {
        case .tab(let tab):
            return "tab-\(tab.rawValue)"
        case .recordingsFilter(let filter):
            return "recordings-filter-\(filter.rawValue)"
        case .recordingsSeries(let seriesName):
            return "recordings-series-\(seriesName)"
        case .recordingsSeriesMore:
            return "recordings-series-menu"
        case .topicKeyword(let keyword):
            return "topic-keyword-\(keyword)"
        case .topicManage:
            return "topic-manage"
        case .guideAll:
            return "guide-all"
        case .guideGroup(let groupId):
            return "guide-group-\(groupId)"
        case .channelAll:
            return "channel-all"
        case .channelGroup(let groupId):
            return "channel-group-\(groupId)"
        #if DISPATCHERPVR
        case .vod(let kind):
            return "vod-kind-\(kind.rawValue)"
        case .guideProfile(let profileId):
            return "guide-profile-\(profileId)"
        case .channelProfile(let profileId):
            return "channel-profile-\(profileId)"
        #endif
        }
    }

    private func tvOSSidebarStaticSubRow(label: String) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: Theme.radius(2))
                .fill(Color.clear)
                .frame(width: 3, height: 22)
            Text(label)
                .font(.tvSidebar)
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.vertical, 6)
        .padding(.leading, tvOSSidebarSubRowIndent)
    }

    @ViewBuilder
    private func tvOSSidebarBadge(for tab: Tab) -> some View {
        #if DISPATCHERPVR
        if tab == .stats {
            HStack(spacing: 6) {
                if appState.hasM3UErrors {
                    Circle()
                        .fill(Theme.error)
                        .frame(width: 10, height: 10)
                }
                if appState.activeStreamCount > 0 {
                    Text("\(appState.activeStreamCount)")
                        .font(.tvSidebarScaled(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textOnAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.accent)
                        .clipShape(Capsule())
                }
            }
        }
        #endif
    }
}

// MARK: - tvOS Sidebar Focus Item

enum TVSidebarItem: Hashable {
    case tab(Tab)
    case recordingsFilter(RecordingsFilter)
    case recordingsSeries(String)
    case recordingsSeriesMore
    case topicKeyword(String)
    case topicManage
    case guideAll
    case guideGroup(Int)
    /// Channels-page sub-menu items (issue #105). Mirror the guide's
    /// sub-menu items but target the channels tab; selection writes to the
    /// same `guideGroupFilter` / `guideProfileFilter` state.
    case channelAll
    case channelGroup(Int)
    #if DISPATCHERPVR
    case guideProfile(Int)
    case channelProfile(Int)
    /// On Demand sub-menu: Movies or Series (#17).
    case vod(VODKind)
    #endif
}
#endif

// MARK: - macOS Navigation

#if os(macOS)
private struct MacOSDetailTopInsetModifier: ViewModifier {
    let tab: Tab
    @State private var isFullScreen: Bool = {
        NSApp.keyWindow?.styleMask.contains(.fullScreen) ?? false
    }()

    func body(content: Content) -> some View {
        Group {
            if tab == .guide {
                if isFullScreen {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 48)
                        content
                    }
                } else {
                    content
                }
            } else if isFullScreen {
                // In fullscreen there is no title-bar safe area, so don't ignore
                // it (and don't add the windowed-mode spacer) — otherwise the
                // top of the content gets clipped under the auto-hide menubar.
                content
            } else {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 15)
                    content
                }
                .ignoresSafeArea(.container, edges: .top)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in
            isFullScreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
            isFullScreen = false
        }
    }
}

struct MacOSNavigation: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var epgCache: EPGCache
    /// Lives above the player/navigation conditional so the selected guide day
    /// survives while PlayerView temporarily owns the whole macOS window.
    @StateObject private var guideViewModel = GuideViewModel()

    @State private var searchText = ""
    @State private var showSearchDropdown = false
    @State private var channelMatchCount = 0
    @State private var programMatchCount = 0
    @State private var matchingGroups: [ChannelGroup] = []
    @State private var searchDebounceTask: Task<Void, Never>?
    @State private var lastSearchedText = ""
    @State private var guideSidebarPreferences = UserPreferences.load()

    /// Channel profiles are a Dispatcharr concept, so the profile half of the
    /// guide/channels sub-menus is compiled out of the NextPVR build (#158).
    private var guideSidebarShowsProfiles: Bool {
        #if DISPATCHERPVR
        return guideSidebarPreferences.guideShowProfilesInSidebar
        #else
        return false
        #endif
    }

    var body: some View {
        Group {
            if appState.isShowingPlayer, let url = appState.currentlyPlayingURL, let playback = appState.currentlyPlayingID {
                // Show player taking over the entire window
                PlayerView(
                    playback: playback,
                    url: url,
                    title: appState.currentlyPlayingTitle ?? "",
                    recordingId: appState.currentlyPlayingRecordingId,
                    downloadId: appState.currentlyPlayingDownloadId,
                    resumePosition: appState.currentlyPlayingResumePosition,
                    isRecordingInProgress: appState.currentlyPlayingIsRecordingInProgress,
                    recordingStartTime: appState.currentlyPlayingRecordingStartTime,
                    catchupSessionId: appState.currentlyPlayingCatchupSessionId,
                    catchupProgram: appState.currentlyPlayingCatchupProgram,
                    vodId: appState.currentlyPlayingVODId
                )
                .id(playback)
            } else {
                // Show regular navigation with sidebar
                NavigationSplitView {
                    macSidebar
                        .navigationSplitViewColumnWidth(min: 220, ideal: 240)
                } detail: {
                    ZStack(alignment: .bottom) {
                        // Detail content
                        Group {
                            switch appState.selectedTab {
                            case .guide:
                                NavigationStack {
                                    GuideView()
                                        .environmentObject(guideViewModel)
                                }
                            case .channels:
                                ChannelsView()
                            case .topics:
                                TopicsView()
                            case .calendar:
                                CalendarTabView()
                            case .search:
                                SearchView()
                            case .recordings:
                                RecordingsListView()
                            #if DISPATCHERPVR
                            case .vod:
                                VODView()
                            #endif
                            case .downloads:
                                DownloadsView()
                            #if DISPATCHERPVR
                            case .stats:
                                StatsView()
                            #endif
                            case .settings:
                                SettingsView()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        // Dismiss layer when dropdown showing
                        .overlay {
                            if showSearchDropdown {
                                Color.black.opacity(0.01)
                                    .onTapGesture {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            showSearchDropdown = false
                                        }
                                    }
                            }
                        }
                        // Search field + dropdown in the guide header's
                        // trailing slot (guide tab only). Applied before the
                        // inset modifier so both move together in fullscreen.
                        .overlay(alignment: .topTrailing) {
                            if appState.selectedTab == .guide {
                                VStack(alignment: .trailing, spacing: 6) {
                                    macSearchBar
                                        .frame(width: MacGuideHeaderMetrics.searchWidth)
                                    if showSearchDropdown {
                                        macSearchDropdown
                                            .frame(width: 360)
                                            .transition(.opacity.combined(with: .move(edge: .top)))
                                    }
                                }
                                .padding(.top, (MacGuideHeaderMetrics.height - MacGuideHeaderMetrics.searchHeight) / 2)
                                .padding(.trailing, MacGuideHeaderMetrics.horizontalPadding)
                                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: showSearchDropdown)
                            }
                        }
                        .modifier(MacOSDetailTopInsetModifier(tab: appState.selectedTab))
                    }
                }
            }
        }
        .onChange(of: searchText) { newValue in
            searchDebounceTask?.cancel()
            if newValue.count < 2 {
                showSearchDropdown = false
                channelMatchCount = 0
                programMatchCount = 0
                matchingGroups = []
                lastSearchedText = ""
                return
            }
            guard newValue != lastSearchedText else { return }
            searchDebounceTask = Task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                let channels = epgCache.filteredChannels(matching: newValue).count
                let programs = await epgCache.searchProgramsCount(query: newValue)
                guard !Task.isCancelled else { return }
                channelMatchCount = channels
                programMatchCount = programs
                matchingGroups = epgCache.channelGroups(matching: newValue)
                lastSearchedText = newValue
                withAnimation(.easeInOut(duration: 0.2)) {
                    showSearchDropdown = true
                }
            }
        }
        .onChange(of: appState.selectedTab) { _ in
            withAnimation(.easeInOut(duration: 0.2)) {
                showSearchDropdown = false
            }
        }
        .onAppear {
            appState.topicKeywords = UserPreferences.load().keywords
            guideSidebarPreferences = UserPreferences.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidSync)) { _ in
            guideSidebarPreferences = UserPreferences.load()
        }
    }

    // MARK: - macOS Sidebar

    private var macSidebar: some View {
        List {
            ForEach(Tab.macOSTabs(userLevel: appState.userLevel, hideRecordings: appState.hideRecordings, showsVOD: appState.showsVOD)) { tab in
                if tab == .recordings {
                    Section {
                        if appState.recordingsHasActive {
                            macSidebarSubRow(label: "Active (\(appState.activeRecordingCount))", filter: .recording)
                        }
                        macSidebarSubRow(label: "Completed", filter: .completed)
                        macSidebarSubRow(label: "Scheduled", filter: .scheduled)
                        macSidebarSeriesMoreRow()
                    } header: {
                        macSidebarHeader(icon: tab.icon, label: tab.label)
                    }
                } else if tab.isVOD {
                    #if DISPATCHERPVR
                    Section {
                        ForEach(appState.vodCounts.availableKinds) { kind in
                            macSidebarVODSubRow(kind)
                        }
                    } header: {
                        macSidebarHeader(icon: tab.icon, label: tab.label)
                    }
                    #endif
                } else if tab == .topics {
                    Section {
                        ForEach(appState.topicKeywords, id: \.self) { keyword in
                            macSidebarTopicSubRow(keyword: keyword)
                        }
                    } header: {
                        macSidebarHeader(icon: tab.icon, label: tab.label)
                    }
                } else if tab == .guide {
                    if guideSidebarPreferences.guideShowGroupsInSidebar || guideSidebarShowsProfiles {
                        Section {
                            macSidebarGuideAllRow()

                            if guideSidebarPreferences.guideShowGroupsInSidebar {
                                let populatedGroups = epgCache.populatedChannelGroups
                                ForEach(populatedGroups.filter { guideSidebarPreferences.guideGroupIds.isEmpty || guideSidebarPreferences.guideGroupIds.contains($0.id) }) { group in
                                    macSidebarGuideGroupSubRow(group: group)
                                }
                            }

                            #if DISPATCHERPVR
                            if guideSidebarPreferences.guideShowProfilesInSidebar {
                                let populatedProfiles = epgCache.channelProfiles.filter { profile in
                                    epgCache.guideSidebarChannels.contains { profile.channels.contains($0.id) }
                                }
                                ForEach(populatedProfiles.filter { guideSidebarPreferences.guideProfileIds.isEmpty || guideSidebarPreferences.guideProfileIds.contains($0.id) }) { profile in
                                    macSidebarGuideProfileSubRow(profile: profile)
                                }
                            }
                            #endif
                        } header: {
                            macSidebarHeader(icon: tab.icon, label: tab.label)
                        }
                    } else {
                        macSidebarRow(tab: tab)
                    }
                } else if tab == .channels {
                    // Channels section mirrors the guide's sub-menu UX
                    // (issue #105). Reuses the same group/profile filter
                    // state and the existing `guideShowGroupsInSidebar` /
                    // `guideShowProfilesInSidebar` preferences — no new
                    // settings are required.
                    if guideSidebarPreferences.guideShowGroupsInSidebar || guideSidebarShowsProfiles {
                        Section {
                            macSidebarChannelAllRow()

                            if guideSidebarPreferences.guideShowGroupsInSidebar {
                                let populatedGroups = epgCache.populatedChannelGroups
                                ForEach(populatedGroups.filter { guideSidebarPreferences.guideGroupIds.isEmpty || guideSidebarPreferences.guideGroupIds.contains($0.id) }) { group in
                                    macSidebarChannelGroupSubRow(group: group)
                                }
                            }

                            #if DISPATCHERPVR
                            if guideSidebarPreferences.guideShowProfilesInSidebar {
                                let populatedProfiles = epgCache.channelProfiles.filter { profile in
                                    epgCache.guideSidebarChannels.contains { profile.channels.contains($0.id) }
                                }
                                ForEach(populatedProfiles.filter { guideSidebarPreferences.guideProfileIds.isEmpty || guideSidebarPreferences.guideProfileIds.contains($0.id) }) { profile in
                                    macSidebarChannelProfileSubRow(profile: profile)
                                }
                            }
                            #endif
                        } header: {
                            macSidebarHeader(icon: tab.icon, label: tab.label)
                        }
                    } else {
                        macSidebarRow(tab: tab)
                    }
                } else {
                    macSidebarRow(tab: tab)
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func macSidebarHeader(icon: String, label: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 20)
            Text(label)
                .font(.subheadline.weight(.semibold))
            Spacer()
        }
        // Same ink as the plain top-level rows (Calendar, Downloads, …).
        .foregroundStyle(Theme.textPrimary)
        .padding(.vertical, 2)
        // Section headers sit shallower than list rows; this lines their icon
        // and label up with the top-level rows' (whose 8pt highlight padding
        // starts at the row edge).
        .padding(.leading, 10)
    }

    private func macSidebarRow(tab: Tab) -> some View {
        let isSelected = appState.selectedTab == tab
        return Button {
            if tab == .guide {
                appState.guideGroupFilter = nil
                appState.guideProfileFilter = nil
                appState.guideChannelFilter = ""
            }
            appState.selectedTab = tab
        } label: {
            // Same icon, type and spacing as `macSidebarHeader`, so top-level
            // rows line up with the section headers above them.
            HStack(spacing: 8) {
                Image(systemName: tab.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 20)
                Text(tab.label)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if tab == .recordings && appState.recordingsHasActive {
                    Circle().fill(Theme.recording).frame(width: 8, height: 8)
                }
                if tab == .downloads, appState.activeDownloadCount > 0 {
                    Text("\(appState.activeDownloadCount)")
                        .font(.caption2.bold())
                        .foregroundStyle(Theme.textOnAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.accent)
                        .clipShape(Capsule())
                        .accessibilityIdentifier("downloads-active-badge")
                }
                #if DISPATCHERPVR
                if tab == .stats {
                    if appState.hasM3UErrors {
                        Circle().fill(Theme.error).frame(width: 8, height: 8)
                    }
                    if appState.activeStreamCount > 0 {
                        Text("\(appState.activeStreamCount)")
                            .font(.caption2.bold())
                            .foregroundStyle(Theme.textOnAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.accent)
                            .clipShape(Capsule())
                    }
                }
                #endif
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sidebar-\(tab.rawValue)")
    }

    private func macSidebarSubRow(label: String, filter: RecordingsFilter) -> some View {
        let isSelected = appState.selectedTab == .recordings &&
            !appState.hasSelectedRecordingsSeries &&
            !appState.showingRecordingsSeriesList &&
            appState.recordingsFilter == filter
        return Button {
            appState.setRecordingsFilter(filter, userInitiated: true)
            appState.selectedTab = .recordings
        } label: {
            HStack {
                Text(label)
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recordings-filter-\(filter.rawValue)")
    }

    private func macSidebarSeriesMoreRow() -> some View {
        let isSelected = appState.selectedTab == .recordings &&
            (appState.showingRecordingsSeriesList || appState.hasSelectedRecordingsSeries)
        return Button {
            appState.showRecordingsSeriesMenu(userInitiated: true)
            appState.selectedTab = .recordings
        } label: {
            HStack {
                Text("Series")
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recordings-series-menu")
    }

    #if DISPATCHERPVR
    private func macSidebarVODSubRow(_ kind: VODKind) -> some View {
        let isSelected = appState.selectedTab == .vod && appState.vodKind == kind
        return Button {
            appState.showVOD(kind)
            appState.selectedTab = .vod
        } label: {
            HStack {
                Text(kind.title)
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("vod-kind-\(kind.rawValue)")
    }
    #endif

    private func macSidebarGuideAllRow() -> some View {
        let isSelected = appState.selectedTab == .guide && appState.guideGroupFilter == nil && appState.guideProfileFilter == nil
        return Button {
            appState.guideGroupFilter = nil
            appState.guideProfileFilter = nil
            appState.guideChannelFilter = ""
            appState.selectedTab = .guide
        } label: {
            HStack {
                Text("All Channels")
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("guide-all-channels")
    }

    private func macSidebarGuideGroupSubRow(group: ChannelGroup) -> some View {
        let isSelected = appState.selectedTab == .guide && appState.guideGroupFilter == group.id
        return Button {
            appState.guideGroupFilter = group.id
            appState.guideProfileFilter = nil
            appState.guideChannelFilter = ""
            appState.selectedTab = .guide
        } label: {
            HStack {
                Text(group.name)
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("guide-group-\(group.id)")
    }

    #if DISPATCHERPVR
    private func macSidebarGuideProfileSubRow(profile: ChannelProfile) -> some View {
        let isSelected = appState.selectedTab == .guide && appState.guideProfileFilter == profile.id
        return Button {
            appState.guideProfileFilter = profile.id
            appState.guideGroupFilter = nil
            appState.guideChannelFilter = ""
            appState.selectedTab = .guide
        } label: {
            HStack {
                Text(profile.name)
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("guide-profile-\(profile.id)")
    }
    #endif

    private func macSidebarChannelAllRow() -> some View {
        let isSelected = appState.selectedTab == .channels && appState.guideGroupFilter == nil && appState.guideProfileFilter == nil
        return Button {
            appState.guideGroupFilter = nil
            appState.guideProfileFilter = nil
            appState.guideChannelFilter = ""
            appState.selectedTab = .channels
        } label: {
            HStack {
                Text("All Channels")
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("channel-all-channels")
    }

    private func macSidebarChannelGroupSubRow(group: ChannelGroup) -> some View {
        let isSelected = appState.selectedTab == .channels && appState.guideGroupFilter == group.id
        return Button {
            appState.guideGroupFilter = group.id
            appState.guideProfileFilter = nil
            appState.guideChannelFilter = ""
            appState.selectedTab = .channels
        } label: {
            HStack {
                Text(group.name)
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("channel-group-\(group.id)")
    }

    #if DISPATCHERPVR
    private func macSidebarChannelProfileSubRow(profile: ChannelProfile) -> some View {
        let isSelected = appState.selectedTab == .channels && appState.guideProfileFilter == profile.id
        return Button {
            appState.guideProfileFilter = profile.id
            appState.guideGroupFilter = nil
            appState.guideChannelFilter = ""
            appState.selectedTab = .channels
        } label: {
            HStack {
                Text(profile.name)
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("channel-profile-\(profile.id)")
    }
    #endif

    private func macSidebarTopicSubRow(keyword: String) -> some View {
        let isSelected = appState.selectedTab == .topics && appState.selectedTopicKeyword == keyword
        return Button {
            appState.selectedTopicKeyword = keyword
            appState.selectedTab = .topics
        } label: {
            HStack {
                Text(keyword)
                    .font(.subheadline)
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.accent.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius(6)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("topic-keyword-\(keyword)")
    }

    // MARK: - macOS Search Bar

    private var macSearchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textTertiary)

            TextField("Search programs", text: $searchText)
                .font(.archivo(12.5))
                .textFieldStyle(.plain)
                .accessibilityIdentifier("global-search-field")
                .submitLabel(.search)
                .onSubmit {
                    if searchText.count >= 2 {
                        appState.searchQuery = searchText
                        appState.selectedTab = .search
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showSearchDropdown = false
                        }
                    }
                }

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    showSearchDropdown = false
                    appState.guideChannelFilter = ""
                    appState.guideGroupFilter = nil
                    appState.guideProfileFilter = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: MacGuideHeaderMetrics.searchHeight)
        // Closure form: a plain colour background would bleed up into the
        // title bar's safe area.
        .background { MidnightControlShape().fill(MidnightPalette.inputBg) }
        .overlay { MidnightControlShape().strokeBorder(MidnightPalette.line, lineWidth: 1) }
    }

    // MARK: - macOS Search Dropdown

    private var macSearchDropdown: some View {
        VStack(spacing: 0) {
            // Channels row
            Button {
                searchDebounceTask?.cancel()
                lastSearchedText = searchText
                appState.guideGroupFilter = nil
                appState.guideProfileFilter = nil
                appState.guideChannelFilter = searchText
                appState.selectedTab = .guide
                showSearchDropdown = false
            } label: {
                HStack {
                    Image(systemName: "tv")
                        .foregroundStyle(Theme.accent)
                        .frame(width: 24)
                    Text("Channels")
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("(\(channelMatchCount))")
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, Theme.spacingMD)
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .disabled(channelMatchCount == 0)

            if !matchingGroups.isEmpty {
                Divider().overlay(Theme.surfaceHighlight)

                ForEach(matchingGroups) { group in
                    Button {
                        searchDebounceTask?.cancel()
                        lastSearchedText = searchText
                        appState.guideChannelFilter = ""
                        appState.guideGroupFilter = group.id
                        appState.guideProfileFilter = nil
                        appState.selectedTab = .guide
                        showSearchDropdown = false
                    } label: {
                        HStack {
                            Image(systemName: "folder")
                                .foregroundStyle(Theme.accent)
                                .frame(width: 24)
                            Text(group.name)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text("Group")
                                .font(.caption)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .padding(.horizontal, Theme.spacingMD)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(Theme.surfaceHighlight)

            // Programs row
            Button {
                searchDebounceTask?.cancel()
                lastSearchedText = searchText
                appState.searchQuery = searchText
                appState.selectedTab = .search
                showSearchDropdown = false
            } label: {
                HStack {
                    Image(systemName: "film")
                        .foregroundStyle(Theme.accent)
                        .frame(width: 24)
                    Text("Programs")
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("(\(programMatchCount))")
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, Theme.spacingMD)
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .disabled(programMatchCount == 0)
        }
        .background(MidnightPalette.railHead)
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
                .strokeBorder(MidnightPalette.line, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.25), radius: 16, x: 0, y: 2)
    }
}
#endif

#Preview {
    NavigationRouter()
        .environmentObject(AppState())
        .environmentObject(PVRClient())
        .environmentObject(EPGCache())
}
