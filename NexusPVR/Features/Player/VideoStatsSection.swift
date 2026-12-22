//
//  VideoStatsSection.swift
//  nextpvr-apple-client
//
//  Live statistics at the top of the player's Video panel.
//

import SwiftUI

struct VideoStatsSection: View {
    /// Dispatcharr's M3U profile, when known.
    let profile: String?
    let load: (() async -> VideoStats?)?

    @State private var stats: VideoStats?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.spacingMD) {
            if let stats {
                section("Stream", stats.streamRows + profileRows)
                section("Playback", stats.playbackRows)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Read only while the panel is open: each reading asks mpv for a
        // dozen properties, too much to do all the time on an Apple TV.
        .task {
            while !Task.isCancelled {
                if var reading = await load?() {
                    reading.updateDisplayedFps(since: stats)
                    stats = reading
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var profileRows: [VideoStatsRow] {
        profile.map { [VideoStatsRow("Profile", $0)] } ?? []
    }

    private func section(_ title: String, _ rows: [VideoStatsRow]) -> some View {
        VStack(alignment: .leading, spacing: rowSpacing) {
            Text(title)
                .font(rowFont.weight(.semibold))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            ForEach(rows) { row in
                HStack(alignment: .firstTextBaseline) {
                    Text(row.label)
                        .foregroundStyle(.gray)
                    Spacer(minLength: Theme.spacingSM)
                    Text(row.value)
                        .fontWeight(.medium)
                        .monospacedDigit()
                        .foregroundStyle(row.isWarning ? Theme.warning : .white)
                        .multilineTextAlignment(.trailing)
                }
                .font(rowFont)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var rowFont: Font {
        #if os(tvOS)
        .system(size: 24)
        #else
        .caption
        #endif
    }

    private var rowSpacing: CGFloat {
        #if os(tvOS)
        6
        #else
        5
        #endif
    }
}
