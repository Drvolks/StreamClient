//
//  ProxyStatusResponse.swift
//  PVR Client
//
//  Channels Dispatcharr is streaming (/proxy/ts/status)
//

import Foundation

nonisolated struct ProxyStatusResponse: Decodable {
    let count: Int?
    let channels: [ProxyChannelStatus]?

    var activeCount: Int { count ?? channels?.count ?? 0 }
}
