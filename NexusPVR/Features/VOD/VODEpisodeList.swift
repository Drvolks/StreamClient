//
//  VODEpisodeList.swift
//  PVR Client
//
//  A series' seasons and their episodes
//

import SwiftUI

#if DISPATCHERPVR
struct VODEpisodeList: View {
    @ObservedObject var viewModel: VODDetailViewModel
    let focus: FocusState<String?>.Binding
    let play: (_ playable: VODPlayable, _ fromBeginning: Bool) -> Void
    /// The part-watched episode waiting for "Resume" or "Watch from Beginning".
    @State private var resumeCandidate: VODPlayable?

    var body: some View {
        if viewModel.series == nil {
            if viewModel.isLoading { VODDetailView.loading }
        } else if viewModel.seasons.isEmpty {
            // The server fetches a series' episodes from the provider the
            // first time it is opened; that can still be under way.
            VODNote(retryTitle: "Check again", retry: viewModel.load) {
                Text("No episodes yet. The server may still be fetching them from the provider.")
                    .foregroundStyle(MidnightPalette.inkSoft)
            }
            .accessibilityIdentifier("vod-episodes-empty")
        } else {
            if viewModel.seasons.count > 1 {
                VODSeasonPicker(seasons: viewModel.seasons, selection: $viewModel.selectedSeasonNumber, focus: focus)
                    .padding(.top, 16)
            }
            if let season = viewModel.selectedSeason {
                MidnightSectionHeader(title: season.title, meta: viewModel.summary(of: season))
                    .confirmationDialog(
                        "Resume Playback", isPresented: $resumeCandidate.isPresent(), presenting: resumeCandidate
                    ) { playable in
                        Button("Resume") { play(playable, false) }
                        Button("Watch from Beginning") { play(playable, true) }
                        Button("Cancel", role: .cancel) {}
                    } message: { playable in
                        if let position = viewModel.resumePosition(for: playable.uuid) {
                            Text("\(playable.title)\nStopped at \(Double(position).clockText)")
                        }
                    }
                ForEach(season.episodes, content: row)
            }
        }
    }

    private func row(_ episode: VODEpisode) -> some View {
        let state = viewModel.watchState(for: episode.uuid)
        let playable = VODPlayable.episode(episode, seriesName: viewModel.item.name)
        return Button {
            if viewModel.resumePosition(for: episode.uuid) != nil {
                resumeCandidate = playable
            } else {
                play(playable, true)
            }
        } label: {
            VODEpisodeRow(episode: episode, watchState: state, isUpNext: episode.id == viewModel.nextEpisode?.id)
        }
        #if os(tvOS)
        .buttonStyle(TVMidnightButtonStyle())
        #else
        .buttonStyle(.plain)
        #endif
        .contextMenu {
            if state != .new {
                Button("Watch from Beginning", systemImage: "arrow.counterclockwise") { play(playable, true) }
            }
            if state == .watched {
                Button("Mark as Unwatched", systemImage: "circle") { viewModel.markUnwatched(uuid: episode.uuid) }
            } else {
                Button("Mark as Watched", systemImage: "checkmark.circle") {
                    viewModel.markWatched(uuid: episode.uuid, durationSecs: episode.durationSecs)
                }
            }
        }
    }
}
#endif
