//
//  TopicsView.swift
//  PVR Client
//
//  The programs that match the selected topic, by day
//

import SwiftUI

struct TopicsView: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @StateObject private var viewModel = TopicsViewModel()
    @State private var programDetail: ProgramDetail?
    /// Changes when a recording does, so every row checks its own again.
    @State private var refreshTrigger = UUID()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    private var programs: [MatchingProgram] {
        let keyword = appState.selectedTopicKeyword
        return viewModel.matchingPrograms.filter {
            $0.matchedKeyword != MatchingProgram.scheduledKeyword && (keyword.isEmpty || $0.matchedKeyword == keyword)
        }
    }

    private var title: String { appState.selectedTopicKeyword.nonEmpty ?? "Topics" }

    var body: some View {
        PageStack { page }
            .background(MidnightGradients.ground(colorScheme))
            .exitsToSidebar()
            .errorAlert($viewModel.actionError)
            #if os(iOS)
            .onAppear {
                // Until they are loaded, `.task` handles it.
                if !viewModel.keywords.isEmpty { syncSelection() }
            }
            .onChange(of: appState.selectedTab) {
                if appState.selectedTab == .topics { syncSelection() }
            }
            #endif
            .task {
                await load()
                syncSelection()
            }
            .onChange(of: viewModel.keywords) { syncSelection() }
            .onChange(of: scenePhase) {
                if scenePhase == .active { reload() }
            }
            // Opened before the EPG finished loading: there was nothing to match
            // against.
            .onChange(of: epgCache.hasLoaded) {
                if epgCache.hasLoaded { reload() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .recordingsDidChange)) { _ in reload() }
            .onReceive(NotificationCenter.default.publisher(for: .preferencesDidSync)) { _ in viewModel.loadKeywords() }
    }

    private var page: some View {
        VStack(spacing: 0) {
            #if !os(iOS)
            PageHeader(kicker: "Topics", title: title, readout: programs.count.counted("program"))
            #endif
            content
                #if os(iOS)
                .background(MidnightGradients.ground(colorScheme))
                .sidebarMenuToolbar()
                .midnightNavigationTitle(title, kicker: "Topics · \(programs.count.counted("program"))")
                #endif
                .accessibilityIdentifier("topics-view")
                .programDetails($programDetail) { refreshTrigger = UUID() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading && viewModel.matchingPrograms.isEmpty {
            PageMessage.loading("Finding matching programs...")
        } else if programs.isEmpty {
            PageMessage(
                systemImage: "magnifyingglass",
                title: "No Matching Programs",
                detail: "No upcoming programs match: "
                    + (appState.selectedTopicKeyword.nonEmpty ?? viewModel.keywords.joined(separator: ", "))
            )
            .tvOSFocusableEmptyState()
            .accessibilityIdentifier("topics-empty")
        } else {
            list
        }
    }

    private var list: some View {
        MidnightList(refresh: load) {
            ForEach(TopicDaySection.grouped(programs)) { section in
                MidnightListSection(title: section.title, meta: section.programs.count.counted("program")) {
                    ForEach(section.programs) { item in
                        TopicProgramRow(
                            item,
                            onWatch: { playLive(item) },
                            onRecordingChanged: { refreshTrigger = UUID() },
                            onShowDetails: { programDetail = $0 }
                        )
                        .id("\(item.id)-\(refreshTrigger)")
                    }
                }
            }
        }
    }

    /// Keeps the selection on a topic that exists.
    private func syncSelection() {
        appState.topicKeywords = viewModel.keywords
    }

    private func load() async {
        await viewModel.load(using: client, cache: epgCache)
    }

    private func reload() {
        Task { await load() }
    }

    private func playLive(_ item: MatchingProgram) {
        viewModel.perform { _ in
            try await appState.playLive(item.channel, program: item.program.name, using: client)
        }
    }
}

#Preview {
    TopicsView()
        .environmentObject(PVRClient())
        .environmentObject(AppState())
        .environmentObject(EPGCache())
        .preferredColorScheme(.dark)
}
