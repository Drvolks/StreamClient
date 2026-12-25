//
//  DispatcharrProgram.swift
//  DispatcherPVR
//
//  Dispatcharr EPG program API model
//

import Foundation

nonisolated struct DispatcharrProgram: Decodable, Sendable {
    let id: Int
    let idWasSynthetic: Bool
    let startTime: String
    let endTime: String
    let title: String
    let subTitle: String?
    let description: String?
    let tvgId: String?
    let channel: Int?
    let epgDataId: Int?
    let season: Int?
    let episode: Int?
    let bannerURL: String?
    /// The EPG's `<new/>` and `<live/>` tags; false on servers that predate them.
    let isNew: Bool
    let isLive: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case startTime = "start_time"
        case endTime = "end_time"
        case title
        case subTitle = "sub_title"
        case description
        case tvgId = "tvg_id"
        case channel
        case epgDataId = "epg_data_id"
        case season
        case episode
        case isNew = "is_new"
        case isLive = "is_live"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        (id, idWasSynthetic) = try container.lenientID(forKey: .id)
        startTime = try container.decode(String.self, forKey: .startTime)
        endTime = try container.decode(String.self, forKey: .endTime)
        title = try container.decode(String.self, forKey: .title)
        subTitle = try container.decodeIfPresent(String.self, forKey: .subTitle)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        tvgId = try container.decodeIfPresent(String.self, forKey: .tvgId)

        channel = container.lenientInt(forKey: .channel)
        epgDataId = container.lenientInt(forKey: .epgDataId)
        season = try container.decodeIfPresent(Int.self, forKey: .season)
        episode = try container.decodeIfPresent(Int.self, forKey: .episode)
        isNew = (try? container.decodeIfPresent(Bool.self, forKey: .isNew)) ?? false
        isLive = (try? container.decodeIfPresent(Bool.self, forKey: .isLive)) ?? false
        bannerURL = try decoder.artworkURL()
    }

    /// Parsed air time, nil when either end is unreadable or the programme
    /// has no duration.
    var airTime: DateInterval? {
        guard let startDate = EPGDate.iso8601(startTime), let endDate = EPGDate.iso8601(endTime), endDate > startDate else {
            return nil
        }
        return DateInterval(start: startDate, end: endDate)
    }

    func toProgram(channelId: Int? = nil) -> Program? {
        guard let airTime else { return nil }
        return Program(
            id: id,
            name: title,
            subtitle: subTitle,
            desc: description,
            start: Int(airTime.start.timeIntervalSince1970),
            end: Int(airTime.end.timeIntervalSince1970),
            genres: nil,
            channelId: channelId ?? channel,
            season: season,
            episode: episode,
            bannerURL: bannerURL,
            flaggedNew: isNew,
            flaggedLive: isLive
        )
    }
}
