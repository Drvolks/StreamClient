//
//  LandingTabOption.swift
//  PVR Client
//
//  The page the app opens on
//

import Foundation

nonisolated enum LandingTabOption: String, CaseIterable, Codable {
    case guide = "Guide"
    case channels = "Channels"
    case completedRecordings = "CompletedRecordings"
    #if DISPATCHERPVR
    case stats = "Stats"
    /// The On Demand poster indexes (#192). Only offered while the server has
    /// titles of that kind.
    case vodMovies = "VODMovies"
    case vodSeries = "VODSeries"
    #endif

    var label: String {
        switch self {
        case .guide: "Guide"
        case .channels: "Channels"
        case .completedRecordings: "Completed Recordings"
        #if DISPATCHERPVR
        case .stats: "Status"
        case .vodMovies: "On Demand Movies"
        case .vodSeries: "On Demand Series"
        #endif
        }
    }
}
