//
//  RecordingsSeriesSummary.swift
//  nextpvr-apple-client
//
//  Series summary for recordings
//

import Foundation

struct RecordingsSeriesSummary: Identifiable {
    let name: String
    let active: [Recording]
    let completed: [Recording]
    let scheduled: [Recording]

    var id: String { name }
    /// Recording now first, then the past and the coming episodes.
    var all: [Recording] { active + completed + scheduled }
    var bannerURL: String? { all.lazy.compactMap(\.seriesBannerURL).first }
    var unwatchedCount: Int { completed.filter { !$0.isWatched }.count }

    /// "12 recorded · 3 unwatched · 1 scheduled".
    func counts(showsUnwatched: Bool = false, active activeLabel: String) -> String {
        [
            "\(completed.count) recorded",
            showsUnwatched ? "\(unwatchedCount) unwatched" : nil,
            active.isEmpty ? nil : "\(active.count) \(activeLabel)",
            scheduled.isEmpty ? nil : "\(scheduled.count) scheduled"
        ].dotted ?? ""
    }

    /// The recording rule that makes new episodes, or an episode to cancel
    /// in its stead.
    var recurringId: Int? {
        scheduled.lazy.compactMap(\.recurringParent).first
            ?? active.lazy.compactMap(\.recurringParent).first
            ?? scheduled.first?.id
            ?? active.first?.id
    }
}
