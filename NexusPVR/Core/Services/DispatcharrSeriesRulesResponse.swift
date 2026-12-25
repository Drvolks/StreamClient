//
//  DispatcharrSeriesRulesResponse.swift
//  DispatcherPVR
//
//  Answer of the series-rules endpoint
//

import Foundation

nonisolated struct DispatcharrSeriesRulesResponse: Decodable {
    let success: Bool?
    let rules: [DispatcharrSeriesRule]?
}
