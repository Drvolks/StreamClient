//
//  XCLiveStream.swift
//  DispatcherPVR
//
//  A channel in the Xtream Codes API
//

import Foundation

nonisolated struct XCLiveStream: Decodable {
    let num: Int
    let name: String
    let streamId: Int
    let streamIcon: String?
    let categoryId: String?

    enum CodingKeys: String, CodingKey {
        case num, name
        case streamId = "stream_id"
        case streamIcon = "stream_icon"
        case categoryId = "category_id"
    }
}
