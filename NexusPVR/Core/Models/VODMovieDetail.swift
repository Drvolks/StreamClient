//
//  VODMovieDetail.swift
//  DispatcherPVR
//
//  /api/vod/movies/{id}/provider-info/ (#17)
//

import Foundation

nonisolated struct VODMovieDetail: Sendable {
    let id: Int
    let uuid: String
    let name: String
    var plot: String?
    var year: Int?
    var genre: String?
    var director: String?
    var actors: String?
    var country: String?
    var rating: String?
    var durationSecs: Int?
    var cover: String?
    var backdrops: [String] = []
}

nonisolated extension VODMovieDetail: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, uuid, name, description, plot, year, genre, director, actors, country, rating, cover
        case durationSecs = "duration_secs"
        case coverBig = "cover_big"
        case movieImage = "movie_image"
        case backdropPath = "backdrop_path"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ keys: CodingKeys...) -> String? { keys.lazy.compactMap(container.lenientString).first }
        self.init(
            id: try container.decode(Int.self, forKey: .id), uuid: text(.uuid) ?? "", name: text(.name) ?? "",
            plot: text(.plot, .description), year: container.positiveInt(forKey: .year), genre: text(.genre),
            director: text(.director), actors: text(.actors), country: text(.country), rating: text(.rating),
            durationSecs: container.positiveInt(forKey: .durationSecs), cover: text(.coverBig, .cover, .movieImage),
            backdrops: container.lenientStrings(forKey: .backdropPath)
        )
    }
}
