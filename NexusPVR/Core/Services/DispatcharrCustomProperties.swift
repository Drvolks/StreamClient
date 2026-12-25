//
//  DispatcharrCustomProperties.swift
//  DispatcherPVR
//
//  Dispatcharr recording custom properties
//

import Foundation

nonisolated struct DispatcharrCustomProperties: Codable {
    let program: DispatcharrProgramRef?
    var season: Int?
    var episode: Int?
    var fileURL: String?
    var seriesBannerURL: String?

    enum CodingKeys: String, CodingKey {
        case program
        case season
        case episode
        case fileURL = "file_url"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(program, forKey: .program)
        try container.encodeIfPresent(season, forKey: .season)
        try container.encodeIfPresent(episode, forKey: .episode)
        try encoder.encodeArtworkURL(seriesBannerURL, as: "poster_url")
    }
}

nonisolated extension DispatcharrCustomProperties {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            program: try container.decodeIfPresent(DispatcharrProgramRef.self, forKey: .program),
            season: try container.decodeIfPresent(Int.self, forKey: .season),
            episode: try container.decodeIfPresent(Int.self, forKey: .episode),
            fileURL: try container.decodeIfPresent(String.self, forKey: .fileURL),
            seriesBannerURL: try decoder.artworkURL()
        )
    }
}
