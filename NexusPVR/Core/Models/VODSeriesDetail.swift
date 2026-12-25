//
//  VODSeriesDetail.swift
//  DispatcherPVR
//
//  /api/vod/series/{id}/provider-info/?include_episodes=true (#17)
//

import Foundation

nonisolated struct VODSeriesDetail: Sendable {
    let id: Int
    let name: String
    var description: String?
    var year: Int?
    var genre: String?
    var rating: String?
    var cover: VODLogo?
    var backdrops: [String] = []
    /// Ordered by season number, specials (season 0) last.
    var seasons: [VODSeason] = []

    var episodeCount: Int { seasons.reduce(0) { $0 + $1.episodes.count } }

    /// Every episode in watch order.
    var allEpisodes: [VODEpisode] { seasons.flatMap(\.episodes) }

    /// Groups by the episode's own season number rather than the response
    /// key, then orders seasons 1…n with specials last.
    static func seasons(from episodes: [VODEpisode]) -> [VODSeason] {
        Dictionary(grouping: episodes) { max($0.seasonNumber ?? 0, 0) }
            .map { number, episodes in
                VODSeason(
                    number: number,
                    episodes: episodes.sorted {
                        ($0.episodeNumber ?? .max, $0.id) < ($1.episodeNumber ?? .max, $1.id)
                    }
                )
            }
            .sorted { lhs, rhs in
                if (lhs.number == 0) != (rhs.number == 0) { return rhs.number == 0 }
                return lhs.number < rhs.number
            }
    }
}

nonisolated extension VODSeriesDetail: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, name, description, year, genre, rating, cover, episodes
        case backdropPath = "backdrop_path"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Keyed by season number; an unfetched series sends {} or nothing.
        let bySeason = (try? container.decodeIfPresent([String: [VODEpisode]].self, forKey: .episodes)) ?? [:]
        self.init(
            id: try container.decode(Int.self, forKey: .id),
            name: container.lenientString(forKey: .name) ?? "",
            description: container.lenientString(forKey: .description),
            year: container.positiveInt(forKey: .year),
            genre: container.lenientString(forKey: .genre),
            rating: container.lenientString(forKey: .rating),
            cover: try? container.decodeIfPresent(VODLogo.self, forKey: .cover),
            backdrops: container.lenientStrings(forKey: .backdropPath),
            seasons: Self.seasons(from: bySeason.values.flatMap { $0 })
        )
    }
}
