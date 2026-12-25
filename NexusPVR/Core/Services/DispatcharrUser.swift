//
//  DispatcharrUser.swift
//  DispatcherPVR
//
//  The signed-in user
//

import Foundation

nonisolated struct DispatcharrUser: Decodable {
    let userLevel: Int

    enum CodingKeys: String, CodingKey {
        case userLevel = "user_level"
    }
}
