//
//  RecurringRecording.swift
//  nextpvr-apple-client
//
//  Recurring recording model
//

import Foundation

nonisolated struct RecurringRecording: Identifiable {
    let id: Int
    let name: String
    var channelID: Int?
    var channel: String?
    var enabled: Bool?
}

nonisolated extension RecurringRecording: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, name, channelID, channel, enabled, epgTitle
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(Int.self, forKey: .id),
            name: try (try? container.decode(String.self, forKey: .epgTitle)) ?? container.decode(String.self, forKey: .name),
            channelID: try container.decodeIfPresent(Int.self, forKey: .channelID),
            channel: try container.decodeIfPresent(String.self, forKey: .channel),
            enabled: try container.decodeIfPresent(Bool.self, forKey: .enabled)
        )
    }
}
