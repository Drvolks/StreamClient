//
//  RecordingsFilter.swift
//  nextpvr-apple-client
//
//  Recording list filter options
//

import Foundation

enum RecordingsFilter: String, Identifiable {
    case completed = "Completed"
    case recording = "Recording"
    case scheduled = "Scheduled"

    var id: String { rawValue }

    /// Shown when the list is empty.
    var emptyMessage: String {
        switch self {
        case .completed: "No completed recordings."
        case .recording: "No recordings in progress."
        case .scheduled: "No scheduled recordings."
        }
    }
}
