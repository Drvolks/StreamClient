//
//  ChannelsView.swift
//  nextpvr-apple-client
//
//  Every channel as a card with what is on now. Reads the guide's data, so it
//  makes no request of its own but the recordings, for their badges.
//

import SwiftUI

struct ChannelsView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @StateObject private var viewModel = ChannelsViewModel()
    @Environment(\.colorScheme) private var colorScheme
    #if os(tvOS)
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focusedChannelId: Int?
    @State private var openFilter: ChannelFilterKind?
    /// Sets how large a card's contents draw at a fixed column count (#177).
    @State private var gridWidth: CGFloat = 0
    #else
    @State private var showsFilters = false
    #endif

    private var channels: [Channel] {
        epgCache.channels(
            profile: appState.guideProfileFilter, group: appState.guideGroupFilter, matching: appState.guideChannelFilter
        )
    }

    private var title: String {
        epgCache.channelsTitle(group: appState.guideGroupFilter, profile: appState.guideProfileFilter)
    }

    private var hasActiveFilters: Bool {
        appState.guideProfileFilter != nil || appState.guideGroupFilter != nil || !appState.guideChannelFilter.isEmpty
    }

    var body: some View {
        PageStack {
            page
                .accessibilityIdentifier("channels-view")
                .background(MidnightGradients.ground(colorScheme))
                #if os(iOS)
                .midnightNavigationTitle(title, kicker: "Channels · \(channels.count)")
                .toolbar {
                    if !epgCache.filterKinds.isEmpty {
                        ToolbarItem(placement: .automatic) { filterToggle }
                    }
                }
                .searchable(text: $appState.guideChannelFilter, prompt: "Search channels")
                .sidebarMenuToolbar()
                #endif
                #if DISPATCHERPVR && !os(macOS)
                .navigationDestination(item: $appState.selectedCatchupChannel) { ChannelCatchupView(channel: $0) }
                #endif
        }
        .errorAlert($viewModel.actionError)
        .programDetails($viewModel.programDetail, onDismiss: loadRecordings)
        .task { loadRecordings() }
        .task { await viewModel.keepTime() }
        .onReceive(NotificationCenter.default.publisher(for: .recordingsDidChange)) { _ in loadRecordings() }
        #if os(tvOS)
        .modifier(focusHandling)
        .onChange(of: scenePhase) {
            if scenePhase == .active { viewModel.resume(epgCache, using: client) }
        }
        // The full-screen player keeps scenePhase active: catch up on the
        // clock and REC badges once it closes.
        .onChange(of: appState.isShowingPlayer) {
            if !appState.isShowingPlayer { viewModel.resume(epgCache, using: client, refetchesGuide: false) }
        }
        #endif
    }

    private var page: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            PageHeader(kicker: "Channels", title: title, readout: channels.count.counted("channel")) {} trailing: {
                MacHeaderIconButton(systemImage: "arrow.clockwise", label: "Refresh channels") {
                    Task { await refresh() }
                }
                .disabled(epgCache.isRefreshing)
                .accessibilityIdentifier("channels-refresh-button")
                if !epgCache.filterKinds.isEmpty { filterToggle }
                MidnightSearchField(
                    prompt: "Search channels",
                    text: $appState.guideChannelFilter,
                    width: MacGuideHeaderMetrics.searchWidth,
                    height: MacGuideHeaderMetrics.searchHeight,
                    identifier: "channels-view-field"
                )
            }
            #endif
            if !epgCache.hasLoaded {
                PageMessage.loading("Loading channels...")
            } else if let error = epgCache.error, epgCache.channels.isEmpty {
                PageMessage.error("Unable to load channels", detail: error)
            } else {
                #if os(tvOS)
                TVChannelsHeader(
                    title: title, count: channels.count, openFilter: $openFilter,
                    onRefresh: { Task { await refresh() } }
                )
                #else
                if showsFilters && !epgCache.filterKinds.isEmpty {
                    ChannelFilterPanel(selection: appState.channelFilter, onSelect: appState.selectChannelFilter)
                }
                #endif
                if channels.isEmpty {
                    NoChannelsMessage(hasFilters: hasActiveFilters) { appState.filterGuide() }
                } else {
                    grid
                }
            }
        }
    }

    // MARK: - Grid

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: Self.spacing) {
                ForEach(channels) { channel in
                    card(for: channel)
                        #if DISPATCHERPVR
                        .contextMenu {
                            if channel.isCatchup && channel.catchupDays > 0 {
                                Button("Show Catch-up Programs", systemImage: "clock.arrow.circlepath") {
                                    appState.selectedCatchupChannel = channel
                                }
                            }
                        }
                        #endif
                }
            }
            #if os(tvOS)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
            #endif
            #if os(macOS)
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            #else
            .padding(Theme.spacingMD)
            #endif
        }
        #if os(iOS)
        .refreshable { await refresh() }
        #endif
    }

    #if os(tvOS)
    private static let spacing = Theme.spacingMD

    /// A fixed count when the user picked one in Settings (#177).
    private var columns: [GridItem] {
        if let count = appState.channelsPerRow {
            return Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: count)
        }
        return [GridItem(.adaptive(minimum: 320, maximum: 420), spacing: Self.spacing)]
    }
    #elseif os(macOS)
    private static let spacing: CGFloat = 14
    private let columns = [GridItem(.adaptive(minimum: 176, maximum: 300), spacing: Self.spacing)]
    #else
    private static let spacing = Theme.spacingMD
    /// At least two columns on an iPhone.
    private let columns = [GridItem(.adaptive(minimum: 160, maximum: 240), spacing: Self.spacing)]
    #endif

    private func summary(of channel: Channel, program: Program?) -> ChannelCardSummary {
        ChannelCardSummary(
            channel: channel,
            iconURL: try? client.channelIconURL(channelId: channel.id),
            program: program,
            now: viewModel.now,
            recording: program.flatMap { viewModel.recordings[$0] },
            matchedTopic: program.flatMap { TopicMatcher.matchedKeyword(for: $0, in: appState.topicKeywords) }
        )
    }

    #if os(tvOS)
    private func card(for channel: Channel) -> some View {
        let program = epgCache.currentProgram(for: channel, at: viewModel.now)
        var summary = summary(of: channel, program: program)
        summary.scale = ChannelGridLayout.cardScale(
            columns: appState.channelsPerRow, gridWidth: gridWidth, spacing: Self.spacing
        )
        return Button {
            viewModel.watch(channel, program: program, in: appState, using: client)
        } label: {
            summary.modifier(ChannelCardFrame())
        }
        .buttonStyle(TVMidnightButtonStyle(focusScale: 1.04))
        .focusEffectDisabled()
        .focused($focusedChannelId, equals: channel.id)
        .zIndex(focusedChannelId == channel.id ? 1 : 0)
        .accessibilityIdentifier("channel-card-\(channel.id)")
    }
    #else
    private func card(for channel: Channel) -> some View {
        let program = epgCache.currentProgram(for: channel, at: viewModel.now)
        // The strip only offers these when something is on.
        func withProgram(_ action: @escaping (Program) -> Void) -> () -> Void {
            { program.map(action) }
        }
        return ChannelCard(
            summary: summary(of: channel, program: program),
            canStartOver: program.map { viewModel.canStartOver($0, on: channel) } ?? false,
            showsRecord: !appState.hideRecordings,
            onWatch: { viewModel.watch(channel, program: program, in: appState, using: client) },
            onStartOver: withProgram { viewModel.startOver($0, on: channel, in: appState, using: client) },
            onRecord: withProgram { viewModel.toggleRecording($0, on: channel, using: client) },
            onInfo: withProgram {
                viewModel.programDetail = ProgramDetail(
                    program: $0, channel: channel, recordingId: viewModel.recordings[$0]?.id
                )
            }
        )
    }

    private var filterToggle: some View {
        FilterToggleButton(isShown: $showsFilters, isActive: hasActiveFilters)
    }
    #endif

    private func loadRecordings() {
        Task { await viewModel.loadRecordings(using: client) }
    }

    private func refresh() async {
        await viewModel.refresh(epgCache, using: client)
    }

    #if os(tvOS)
    private var focusHandling: ChannelsFocusModifier {
        ChannelsFocusModifier(
            channelIds: channels.map(\.id), focused: $focusedChannelId, openFilter: $openFilter,
            focusFirstRequest: appState.tvosChannelsFocusFirstRequest
        )
    }
    #endif
}

#Preview {
    ChannelsView()
        .environmentObject(PVRClient())
        .environmentObject(AppState())
        .environmentObject(EPGCache())
        .preferredColorScheme(.dark)
}
