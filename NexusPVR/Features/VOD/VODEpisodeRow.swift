//
//  VODEpisodeRow.swift
//  PVR Client
//
//  An episode on a series' page, laid out like a recorded episode
//

import SwiftUI

#if DISPATCHERPVR
struct VODEpisodeRow: View {
    let episode: VODEpisode
    let watchState: RecordingWatchState
    /// The episode the series page offers to play next.
    var isUpNext = false

    @Environment(\.rowInk) private var ink

    var body: some View {
        layout
            // The series page has margins of its own.
            .midnightRow(inset: 10)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("vod-episode-\(episode.code ?? String(episode.id))")
    }

    #if os(tvOS)
    private var layout: some View {
        HStack(alignment: .top, spacing: Theme.spacingLG) {
            VStack(alignment: .leading, spacing: Theme.Row.spacing) {
                MidnightRowTitle(code: episode.code, episode.displayName)
                text
            }
            Spacer(minLength: Theme.spacingSM)
            MidnightRowFacts(facts: [episode.metaLine.nonEmpty]) { chip }
        }
    }
    #else
    private var layout: some View {
        VStack(alignment: .leading, spacing: Theme.Row.spacing) {
            MidnightRowTitle(code: episode.code, episode.displayName) {
                Spacer(minLength: 6)
                chip.fixedSize()
            }
            if let meta = episode.metaLine.nonEmpty {
                Text(meta).rowText(.meta)
            }
            text
        }
    }
    #endif

    @ViewBuilder
    private var text: some View {
        if let description = episode.description {
            Text(description).rowText(.description)
        }
        if case .resume(let fraction) = watchState {
            MidnightProgressBar.watched(fraction).frame(maxWidth: 420, alignment: .leading)
        }
    }

    @ViewBuilder
    private var chip: some View {
        if watchState != .new {
            WatchStateChip(state: watchState)
        } else if isUpNext {
            MidnightChip(text: "Up next", ink: ink.accent, line: ink.accentLine)
        }
    }
}
#endif
