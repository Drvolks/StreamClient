//
//  DispatcharrSeriesRulesEvaluation.swift
//  DispatcherPVR
//
//  What evaluating the series rules scheduled
//

import Foundation

nonisolated struct DispatcharrSeriesRulesEvaluation: Decodable {
    let success: Bool?
    let scheduled: Int?
    let details: [Detail]?

    struct Detail: Decodable {
        let created: Int?
    }

    var createdRecordings: Bool {
        (scheduled ?? 0) > 0 || (details ?? []).contains { ($0.created ?? 0) > 0 }
    }
}
