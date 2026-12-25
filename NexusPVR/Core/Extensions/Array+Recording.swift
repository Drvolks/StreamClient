//
//  Array+Recording.swift
//  PVR Client
//
//  Sorting and grouping recordings
//

import Foundation

nonisolated extension Array where Element == Recording {
    /// Earliest first when `.orderedAscending`, latest first otherwise.
    func sortedByStart(_ order: ComparisonResult) -> [Recording] {
        sorted {
            guard let first = $0.startDate, let second = $1.startDate else { return false }
            return first.compare(second) == order
        }
    }

    /// The recordings that belong to a series, by series name.
    func groupedBySeries() -> [String: [Recording]] {
        reduce(into: [:]) { groups, recording in
            guard let name = recording.seriesInfo?.seriesName else { return }
            groups[name, default: []].append(recording)
        }
    }
}
