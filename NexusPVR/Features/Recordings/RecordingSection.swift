//
//  RecordingSection.swift
//  nextpvr-apple-client
//
//  A titled block of the macOS recordings list: one series, or the
//  one-off recordings (Midnight redesign).
//

import Foundation

nonisolated struct RecordingSection: Identifiable, Equatable {
    static let singlesTitle = "Single recordings"

    let title: String
    let isSeries: Bool
    let recordings: [Recording]

    var id: String { (isSeries ? "series-" : "singles-") + title }

    var totalBytes: Int64 {
        recordings.reduce(0) { $0 + ($1.size ?? 0) }
    }

    /// Series sections in name order, each keeping the incoming order of its
    /// recordings, then the one-off recordings last.
    static func grouped(_ recordings: [Recording]) -> [RecordingSection] {
        let singles = recordings.filter { $0.seriesInfo == nil }
        var sections = recordings.groupedBySeries()
            .map { RecordingSection(title: $0.key, isSeries: true, recordings: $0.value) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        if !singles.isEmpty {
            sections.append(RecordingSection(title: singlesTitle, isSeries: false, recordings: singles))
        }
        return sections
    }

    static func == (lhs: RecordingSection, rhs: RecordingSection) -> Bool {
        lhs.id == rhs.id && lhs.recordings.map(\.id) == rhs.recordings.map(\.id)
    }
}
