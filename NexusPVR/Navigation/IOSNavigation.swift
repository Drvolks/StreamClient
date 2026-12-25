//
//  IOSNavigation.swift
//  nextpvr-apple-client
//
//  iPhone and iPad navigation: a page, a menu that slides over it and the
//  search field at the bottom
//

import SwiftUI

#if os(iOS)
struct IOSNavigation: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @StateObject private var guideViewModel = GuideViewModel()
    @StateObject private var search = GuideSearchViewModel()
    @FocusState private var isSearchFocused: Bool

    /// `--demo-mode --demo-sidebar` starts with the menu open (screenshots).
    @State private var isSidebarOpen = ProcessInfo.processInfo.arguments.contains("--demo-mode")
        && ProcessInfo.processInfo.arguments.contains("--demo-sidebar")

    /// The window's safe area as the menu uses it. Kept in state so the menu
    /// follows a turn from one landscape to the other, which changes neither
    /// the size class nor anything else this view observes (#176).
    @State private var sidebarSafeArea = EdgeInsets()

    private var sidebarWidth: CGFloat { 320 + sidebarSafeArea.leading }
    private var showsSearchField: Bool { appState.selectedTab == .guide || appState.selectedTab == .search }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Each page has its own NavigationStack, whose toolbar holds the
            // menu button and handles the Dynamic Island and safe areas.
            TabPage(tab: appState.selectedTab) { IOSGuidePage(guide: guideViewModel) }
                .environment(\.openSidebar) { setSidebar(open: true) }
                // Notes where the screen is touched, for tap-anchored popovers.
                .background(TouchLocationRecorderInstaller())
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Dismiss search dropdown (below the bar so it doesn't intercept bar taps)
            if search.showsResults {
                Color.black.opacity(0.01)
                    .ignoresSafeArea()
                    .onTapGesture {
                        search.hideResults()
                        isSearchFocused = false
                    }
            }

            if !appState.isBottomBarHidden || appState.selectedTab != .guide {
                bottomBar
            }
        }
        .background(Theme.background)
        .overlay {
            if isSidebarOpen {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture { setSidebar(open: false) }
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
        .overlay(alignment: .leading) { sidebar }
        .gesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if !isSidebarOpen && value.startLocation.x < 30 && value.translation.width > 60 {
                        setSidebar(open: true)
                    } else if isSidebarOpen && value.translation.width < -60 {
                        setSidebar(open: false)
                    }
                }
        )
        .fullScreenCover(isPresented: $appState.isShowingPlayer) {
            CurrentPlayerView().statusBarHidden()
        }
        .onReceive(NotificationCenter.default.publisher(for: .restoreFromPiP)) { _ in
            appState.isShowingPlayer = true
        }
        .onChange(of: search.text) { searchTextChanged() }
        .onChange(of: appState.selectedTab) {
            withAnimation(.easeInOut(duration: 0.2)) {
                search.showsResults = false
                appState.isBottomBarHidden = false
            }
        }
        .background {
            Button("", action: focusSearchField)
                .keyboardShortcut("f", modifiers: .command)
                .hidden()
        }
    }

    // MARK: - Search

    private var bottomBar: some View {
        VStack(spacing: 6) {
            if search.showsResults {
                GuideSearchResults(search: search) { isSearchFocused = false }
                    .midnightFloatingGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .padding(.horizontal, Theme.spacingMD)
            }

            HStack(spacing: 10) {
                if showsSearchField {
                    GuideSearchField(search: search, isFocused: $isSearchFocused)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.spacingMD)
        }
        .padding(.bottom, 16)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: search.showsResults)
    }

    private func searchTextChanged() {
        guard appState.selectedTab == .search else {
            search.search(in: epgCache)
            return
        }
        // The search page follows the field; clearing it goes back to the guide.
        search.showsResults = false
        let query = search.text
        if query.isEmpty {
            appState.searchQuery = ""
            appState.selectedTab = .guide
        } else {
            Task { appState.searchQuery = query }
        }
    }

    private func focusSearchField() {
        guard showsSearchField else { return }
        isSearchFocused = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        HStack(spacing: 0) {
            IOSSidebar(safeArea: sidebarSafeArea) { setSidebar(open: false) }
                .frame(width: sidebarWidth)
                .background(Theme.surface)
                .clipShape(
                    UnevenRoundedRectangle(
                        bottomTrailingRadius: Theme.cornerRadiusLG, topTrailingRadius: Theme.cornerRadiusLG
                    )
                )
                .shadow(color: .black.opacity(0.3), radius: 20, x: 5, y: 0)
            Spacer()
        }
        .offset(x: isSidebarOpen ? 0 : -sidebarWidth - 20)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isSidebarOpen)
        .ignoresSafeArea()
    }

    private func setSidebar(open: Bool) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { isSidebarOpen = open }
    }

    /// Read from UIKit.
    private static var windowSafeArea: EdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.flatMap(\.windows).first
        guard let insets = window?.safeAreaInsets else { return EdgeInsets() }
        // Sideways, only the Dynamic Island's side needs clearing (#176).
        let island = IslandInsets.current
        return EdgeInsets(top: insets.top, leading: island.left, bottom: insets.bottom, trailing: island.right)
    }
}
#endif
