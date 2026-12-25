//
//  VODItem.swift
//  DispatcherPVR
//
//  A movie or series as listed by /api/vod/movies/ and /api/vod/series/ (#17)
//

import Foundation

nonisolated struct VODItem: Identifiable, Hashable, Sendable {
    /// Movie and series ids overlap, so identity includes the kind.
    var id: String { "\(kind.categoryType)-\(itemId)" }

    let itemId: Int
    let uuid: String
    let name: String
    /// The list endpoints don't say which they are; the client stamps it.
    var kind: VODKind
    var description: String?
    var year: Int?
    var rating: String?
    var genre: String?
    /// Movies only.
    var durationSecs: Int?
    /// Series only, when the server has counted them.
    var episodeCount: Int?
    var logo: VODLogo?

    func stamped(_ kind: VODKind) -> VODItem {
        var copy = self
        copy.kind = kind
        return copy
    }

    /// "2019 · 1h 42m · Comedy" under a poster.
    var metaLine: String {
        let episodes = episodeCount.flatMap { $0 > 0 ? $0.counted("episode") : nil }
        let mainGenre = genre?.split(separator: ",").first?.trimmingCharacters(in: .whitespaces)
        return [year.map(String.init), durationSecs.map(formatDuration), episodes, mainGenre].dotted ?? ""
    }
}

nonisolated extension VODItem: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, uuid, name, description, year, rating, genre, logo
        case durationSecs = "duration_secs"
        case episodeCount = "episode_count"
        case contentType = "content_type"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            itemId: try container.decode(Int.self, forKey: .id),
            uuid: container.lenientString(forKey: .uuid) ?? "",
            name: container.lenientString(forKey: .name) ?? "",
            kind: container.lenientString(forKey: .contentType) == VODKind.series.categoryType ? .series : .movies,
            description: container.lenientString(forKey: .description),
            year: container.positiveInt(forKey: .year),
            rating: container.lenientString(forKey: .rating),
            genre: container.lenientString(forKey: .genre),
            durationSecs: container.positiveInt(forKey: .durationSecs),
            episodeCount: container.lenientInt(forKey: .episodeCount),
            logo: try? container.decodeIfPresent(VODLogo.self, forKey: .logo)
        )
    }
}
