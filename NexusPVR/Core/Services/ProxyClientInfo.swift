//
//  ProxyClientInfo.swift
//  PVR Client
//
//  A viewer of a channel Dispatcharr is streaming
//

import Foundation

nonisolated struct ProxyClientInfo: Decodable, Identifiable {
    var id: String { clientId ?? ipAddress + userAgent }

    let ipAddress: String
    let userAgent: String
    let clientId: String?
    let connectedSince: Double?
    let connectedAt: Double?

    var connectedTime: Double? {
        connectedAt.map { max(0, Date().timeIntervalSince1970 - $0) } ?? connectedSince
    }

    enum CodingKeys: String, CodingKey {
        case ipAddress = "ip_address"
        case userAgent = "user_agent"
        case clientId = "client_id"
        case connectedSince = "connected_since"
        case connectedAt = "connected_at"
    }
}
