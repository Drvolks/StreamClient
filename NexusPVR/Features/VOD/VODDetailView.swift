//
//  VODDetailView.swift
//  DispatcherPVR
//
//  The page of one On Demand title (#17), laid out like a recorded series:
//  the poster on its fanart, then for a movie what it is about, for a series
//  its seasons and episodes.
//

#if DISPATCHERPVR
import SwiftUI

struct VODDetailView: View {
    @ObservedObject var client: PVRClient
    @ObservedObject var appState: AppState
    @StateObject private var viewModel: VODDetailViewModel
    /// The On Demand page's focus, which tells it whether a left press moved
    /// between this page's buttons or should go to the sidebar.
    private let focus: FocusState<String?>.Binding
    @State private var showingStreamPicker = false

    static let playFocusKey = "vod-focus-play"
    static let startOverFocusKey = "vod-focus-start-over"
    static let streamFocusKey = "vod-focus-stream"

    static var loading: some View {
        ProgressView()
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.spacingLG)
    }

    init(item: VODItem, client: PVRClient, appState: AppState, focus: FocusState<String?>.Binding) {
        self.client = client
        self.appState = appState
        self.focus = focus
        self._viewModel = StateObject(wrappedValue: VODDetailViewModel(
            item: item, provider: client, seededProgress: client.config.isDemoMode ? DemoVODLibrary.seededProgress : [:]
        ))
    }

    private var item: VODItem { viewModel.item }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: VODMetrics.rowSpacing) {
                #if os(iOS)
                MidnightBackButton(title: "All \(item.kind.title.lowercased())", identifier: "vod-back-button") {
                    appState.selectedVODItem = nil
                }
                #endif
                hero.padding(.top, 14)
                actions.padding(.top, 14)
                if let error = viewModel.error {
                    VODNote(retryTitle: "Try again", retry: viewModel.load) {
                        Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                    }
                    .accessibilityIdentifier("vod-detail-error")
                }
                overview
                switch item.kind {
                case .movies: credits
                case .series: VODEpisodeList(viewModel: viewModel, focus: focus, play: play)
                }
                PageBottomSpacer()
            }
            .padding(.horizontal, VODMetrics.margin)
        }
        .accessibilityIdentifier("vod-detail")
        .task { await viewModel.load() }
        .onReceive(NotificationCenter.default.publisher(for: .vodProgressDidChange)) { _ in
            viewModel.reloadProgress()
        }
        #if os(tvOS)
        .onAppear {
            DispatchQueue.main.async { focus.wrappedValue = Self.playFocusKey }
        }
        #endif
    }

    private var hero: some View {
        PosterHero(
            posterURL: client.vodImageURL(viewModel.posterReference),
            fanartURL: client.vodImageURL(viewModel.fanartReference)
        ) { scale in
            HStack(alignment: .top, spacing: 26 * scale) {
                ForEach(viewModel.facts, id: \.label) { fact in
                    PosterHeroFact(label: fact.label, value: fact.value, scale: scale)
                }
            }
            if let tagline = viewModel.tagline {
                Text(tagline)
                    .midnightMeta(12.5 * scale, weight: .semibold)
                    .foregroundStyle(MidnightPalette.ink)
                    .lineLimit(2)
            }
        }
    }

    // MARK: - Actions

    @ViewBuilder
    private var actions: some View {
        if let playable = viewModel.primaryPlayable {
            #if os(tvOS)
            HStack(spacing: 10) {
                playButtons(playable)
                streamPicker
                Spacer(minLength: 0)
            }
            .focusSection()
            #else
            // The stream picker sits beside Play when there is room, under it
            // on a phone.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    playButtons(playable)
                    streamPicker
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        playButtons(playable)
                        Spacer(minLength: 0)
                    }
                    streamPicker
                }
            }
            #endif
        }
    }

    @ViewBuilder
    private func playButtons(_ playable: VODPlayable) -> some View {
        MidnightButton(title: viewModel.primaryTitle, systemImage: "play.fill", isPrimary: true) {
            play(playable)
        }
        .textCase(.uppercase)
        .accessibilityIdentifier("vod-play-button")
        .focused(focus, equals: Self.playFocusKey)

        if item.kind == .movies, viewModel.watchState(for: playable.uuid) != .new {
            MidnightButton(title: "Start over", systemImage: "gobackward") {
                play(playable, fromBeginning: true)
            }
            .textCase(.uppercase)
            .focused(focus, equals: Self.startOverFocusKey)
        }
        if let remaining = viewModel.remainingText(for: playable.uuid) {
            Text(remaining)
                .midnightMeta(VODMetrics.label + 2)
                .foregroundStyle(MidnightPalette.inkSoft)
                .fixedSize()
        }
    }

    /// Which source to play, when the title has more than one (as in
    /// Dispatcharr's own "Stream Selection").
    @ViewBuilder
    private var streamPicker: some View {
        if !viewModel.streams.isEmpty {
            #if os(tvOS)
            MidnightButton(
                title: viewModel.selectedStream?.label ?? "Stream: Automatic",
                systemImage: "antenna.radiowaves.left.and.right"
            ) {
                showingStreamPicker = true
            }
            .accessibilityIdentifier("vod-stream-picker")
            .focused(focus, equals: Self.streamFocusKey)
            .confirmationDialog("Stream", isPresented: $showingStreamPicker, titleVisibility: .visible) {
                ForEach(viewModel.streamOptions, id: \.value) { option in
                    Button(option.label) { viewModel.selectedStreamId = option.value }
                }
                Button("Cancel", role: .cancel) {}
            }
            #else
            HStack(spacing: 8) {
                Text("Stream")
                    .midnightKicker(VODMetrics.label)
                    .foregroundStyle(MidnightPalette.inkSoft)
                    // Never squeezed into a letter-per-line column: when the
                    // row is too narrow, `actions` moves the picker under Play.
                    .fixedSize()
                MidnightPicker(title: "Stream", selection: $viewModel.selectedStreamId, options: viewModel.streamOptions)
                    .accessibilityIdentifier("vod-stream-picker")
            }
            #endif
        }
    }

    private func play(_ playable: VODPlayable, fromBeginning: Bool = false) {
        appState.perform { appState in
            appState.playStream(
                url: try client.vodStreamURL(for: playable, stream: viewModel.selectedStream),
                title: playable.title,
                // The demo clip is shorter than the positions the demo library
                // pretends to have saved.
                resumePosition: fromBeginning || client.config.isDemoMode ? nil : viewModel.resumePosition(for: playable.uuid),
                vodId: playable.uuid,
                fromBeginning: fromBeginning
            )
        }
    }

    // MARK: - About

    @ViewBuilder
    private var overview: some View {
        if let text = viewModel.overview {
            MidnightSectionHeader(title: "Overview", meta: "")
            Text(text)
                .font(VODMetrics.body)
                .foregroundStyle(MidnightPalette.inkSoft)
                .lineSpacing(3)
                .frame(maxWidth: 900, alignment: .leading)
                .padding(.top, 10)
                .accessibilityIdentifier("vod-overview")
        }
    }

    @ViewBuilder
    private var credits: some View {
        if viewModel.movie == nil && viewModel.isLoading {
            Self.loading
        } else if !viewModel.credits.isEmpty {
            MidnightSectionHeader(title: "Credits", meta: "")
            ForEach(viewModel.credits, id: \.label) { row in
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.label)
                        .midnightKicker(VODMetrics.label)
                        .foregroundStyle(MidnightPalette.accent)
                    Text(row.value)
                        .font(VODMetrics.body)
                        .foregroundStyle(MidnightPalette.ink)
                }
                .padding(.top, 10)
            }
        }
    }
}
#endif
