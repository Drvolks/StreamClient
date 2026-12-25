//
//  VODEpisode.swift
//  DispatcherPVR
//
//  One episode of a VOD series (#17)
//

import Foundation

nonisolated struct VODEpisode: Identifiable, Hashable, Sendable {
    let id: Int
    let uuid: String
    let name: String
    let seasonNumber: Int?
    let episodeNumber: Int?
    var description: String?
    /// "2008-01-20"
    var airDate: String?
    var durationSecs: Int?

    private static let airDateParser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// "Jan 20, 2008 · 45 min"
    var metaLine: String {
        let date = airDate.flatMap { Self.airDateParser.date(from: String($0.prefix(10))) }
        return [
            date?.formatted(date: .abbreviated, time: .omitted), durationSecs.map { "\(max($0 / 60, 1)) min" }
        ].dotted ?? ""
    }

    /// "S02E05", or "E05" when the season is unknown.
    var code: String? {
        guard let episodeNumber else { return nil }
        let episode = String(format: "E%02d", episodeNumber)
        guard let seasonNumber, seasonNumber > 0 else { return episode }
        return String(format: "S%02d", seasonNumber) + episode
    }

    /// Providers often name an episode "Show - S01E02 - Title"; keep the title.
    var displayName: String {
        let parts = name.components(separatedBy: " - ")
        if parts.count >= 3,
           parts[parts.count - 2].range(of: #"^S\d+E\d+$"#, options: [.regularExpression, .caseInsensitive]) != nil,
           let last = parts.last, !last.isEmpty {
            return last
        }
        if name.isEmpty, let episodeNumber { return "Episode \(episodeNumber)" }
        return name
    }
}

nonisolated extension VODEpisode: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, uuid, name, title, description, plot
        case seasonNumber = "season_number"
        case episodeNumber = "episode_number"
        case airDate = "air_date"
        case durationSecs = "duration_secs"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(Int.self, forKey: .id),
            uuid: container.lenientString(forKey: .uuid) ?? "",
            name: container.lenientString(forKey: .name) ?? container.lenientString(forKey: .title) ?? "",
            seasonNumber: container.lenientInt(forKey: .seasonNumber),
            episodeNumber: container.lenientInt(forKey: .episodeNumber),
            description: container.lenientString(forKey: .description) ?? container.lenientString(forKey: .plot),
            airDate: container.lenientString(forKey: .airDate),
            durationSecs: container.positiveInt(forKey: .durationSecs)
        )
    }
}
