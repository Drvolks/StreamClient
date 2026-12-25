//
//  SeriesCard.swift
//  PVR Client
//
//  A series in the Series grid (Midnight): its poster with the unwatched count,
//  then its name and episode counts
//

import SwiftUI

struct SeriesCard: View {
    let summary: RecordingsSeriesSummary
    let posterURL: URL?
    let action: () -> Void

    var body: some View {
        PosterCard(
            title: summary.name,
            meta: summary.counts(active: "recording"),
            posterURL: posterURL,
            badge: summary.unwatchedCount > 0 ? "\(summary.unwatchedCount) new" : nil,
            identifier: "series-card-\(summary.name)",
            action: action
        )
    }
}
