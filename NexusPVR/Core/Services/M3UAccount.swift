//
//  M3UAccount.swift
//  DispatcherPVR
//
//  M3U account model
//

import Foundation

nonisolated struct M3UAccount: Decodable, Identifiable {
    nonisolated struct Profile: Decodable, Identifiable {
        let id: Int
        let name: String
    }

    let id: Int
    let name: String
    let serverUrl: String
    let status: String
    let updatedAt: String?
    let isActive: Bool
    let locked: Bool
    let accountType: String?
    let profiles: [Profile]

    var isInUse: Bool { isActive && !locked }
    var hasFailed: Bool { status != "success" }

    enum CodingKeys: String, CodingKey {
        case id, name, status, locked, profiles
        case serverUrl = "server_url"
        case updatedAt = "updated_at"
        case isActive = "is_active"
        case accountType = "account_type"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.lenientID(forKey: .id).id
        name = (try? container.decode(String.self, forKey: .name)) ?? "Unknown"
        serverUrl = (try? container.decode(String.self, forKey: .serverUrl)) ?? ""
        status = (try? container.decode(String.self, forKey: .status)) ?? "unknown"
        updatedAt = try? container.decode(String.self, forKey: .updatedAt)
        accountType = try? container.decode(String.self, forKey: .accountType)
        isActive = container.lenientBool(forKey: .isActive) ?? true
        locked = container.lenientBool(forKey: .locked) ?? false
        profiles = (try? container.decode([Profile].self, forKey: .profiles)) ?? []
    }
}
