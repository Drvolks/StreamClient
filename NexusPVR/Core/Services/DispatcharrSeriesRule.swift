//
//  DispatcharrSeriesRule.swift
//  DispatcherPVR
//
//  A series rule, as sent and received
//

import Foundation

nonisolated struct DispatcharrSeriesRule: Codable {
    let mode: String?
    let title: String?
    let tvgId: String?

    enum CodingKeys: String, CodingKey {
        case mode, title
        case tvgId = "tvg_id"
    }
}
