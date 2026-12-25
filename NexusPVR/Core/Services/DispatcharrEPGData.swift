//
//  DispatcharrEPGData.swift
//  DispatcherPVR
//
//  An EPG source entry
//

import Foundation

nonisolated struct DispatcharrEPGData: Decodable, Sendable {
    let tvgId: String?

    enum CodingKeys: String, CodingKey {
        case tvgId = "tvg_id"
    }
}
