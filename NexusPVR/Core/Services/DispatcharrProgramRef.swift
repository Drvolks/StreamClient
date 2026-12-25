//
//  DispatcharrProgramRef.swift
//  DispatcherPVR
//
//  Dispatcharr program reference in recording custom properties
//

import Foundation

nonisolated struct DispatcharrProgramRef: Codable {
    let id: Int?
    let startTime: String?
    let endTime: String?
    let title: String?
    let subTitle: String?
    let description: String?
    let tvgId: String?
    let bannerURL: String?

    enum CodingKeys: String, CodingKey {
        case id
        case startTime = "start_time"
        case endTime = "end_time"
        case title
        case subTitle = "sub_title"
        case description
        case tvgId = "tvg_id"
    }
}

nonisolated extension DispatcharrProgramRef {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) throws -> String? { try container.decodeIfPresent(String.self, forKey: key) }
        self.init(
            id: try container.decodeIfPresent(Int.self, forKey: .id),
            startTime: try text(.startTime), endTime: try text(.endTime),
            title: try text(.title), subTitle: try text(.subTitle), description: try text(.description),
            tvgId: try text(.tvgId), bannerURL: try decoder.artworkURL()
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .id)
        let texts: [(CodingKeys, String?)] = [
            (.startTime, startTime), (.endTime, endTime), (.title, title), (.subTitle, subTitle),
            (.description, description), (.tvgId, tvgId)
        ]
        for (key, text) in texts { try container.encodeIfPresent(text, forKey: key) }
        // Keep using banner_url on outbound payloads.
        try encoder.encodeArtworkURL(bannerURL, as: "banner_url")
    }
}
