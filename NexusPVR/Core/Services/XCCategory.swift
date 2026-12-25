//
//  XCCategory.swift
//  DispatcherPVR
//
//  A channel category in the Xtream Codes API
//

import Foundation

nonisolated struct XCCategory: Decodable {
    let categoryId: String
    let categoryName: String

    enum CodingKeys: String, CodingKey {
        case categoryId = "category_id"
        case categoryName = "category_name"
    }
}
