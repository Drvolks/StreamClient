//
//  Program.swift
//  nextpvr-apple-client
//
//  NextPVR EPG program model
//

import Foundation

private struct DynamicCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init?(intValue: Int) { return nil }
    init?(stringValue: String) { self.stringValue = stringValue }
}

// MARK: - Series Info

nonisolated struct Program: Identifiable, Decodable, Hashable, Sendable {
    let id: Int
    let name: String
    let subtitle: String?
    let desc: String?
    let start: Int // Unix timestamp
    let end: Int   // Unix timestamp
    let genres: [String]?
    let channelId: Int?
    let season: Int?
    let episode: Int?
    let bannerURL: String?
    /// Flagged as new / live by the server's EPG data (Dispatcharr), apart
    /// from any marker in the title. Read `isNew` / `isLiveBroadcast` instead.
    let flaggedNew: Bool
    let flaggedLive: Bool

    var startDate: Date {
        Date(timeIntervalSince1970: TimeInterval(start))
    }

    var endDate: Date {
        Date(timeIntervalSince1970: TimeInterval(end))
    }

    var duration: TimeInterval {
        TimeInterval(end - start)
    }

    var durationMinutes: Int {
        Int(duration / 60)
    }

    var isCurrentlyAiring: Bool {
        let now = Date()
        return startDate <= now && endDate > now
    }

    var hasEnded: Bool {
        Date() > endDate
    }

    /// Whether the program is new: flagged by the server, or its name contains
    /// the "ᴺᵉʷ" marker.
    var isNew: Bool {
        flaggedNew || name.contains(EPGTitleMarkers.new)
    }

    /// Whether the program airs live: flagged by the server, or its name
    /// contains the "ᴸᶦᵛᵉ" marker.
    var isLiveBroadcast: Bool {
        flaggedLive || EPGTitleMarkers.isLive(name)
    }

    /// Like the NEW badge, the LIVE badge drops once the program has ended.
    var shouldShowLiveBadge: Bool {
        isLiveBroadcast && !hasEnded
    }

    /// The EPG may retain the NEW marker after a program has ended. Keep the
    /// underlying metadata intact, but do not present a stale badge in the UI.
    var shouldShowNewBadge: Bool {
        isNew && !hasEnded
    }

    /// Program name with the "ᴺᵉʷ" / "ᴸᶦᵛᵉ" markers and any surrounding line
    /// break stripped
    var cleanName: String {
        EPGTitleMarkers.clean(name)
    }

    var seriesInfo: SeriesInfo? {
        if let season, let episode, season > 0, episode > 0 {
            return SeriesInfo(season: season, episode: episode, seriesName: name)
        }
        return SeriesInfo.parse(name: name, subtitle: subtitle, desc: desc)
    }

    func progress(at date: Date = Date()) -> Double {
        guard isCurrentlyAiring else { return hasEnded ? 1.0 : 0.0 }
        guard duration > 0 else { return 0 }
        let elapsed = date.timeIntervalSince(startDate)
        return min(max(elapsed / duration, 0), 1)
    }

    enum CodingKeys: String, CodingKey {
        case id, eventId = "event_id"
        case name, title
        case subtitle
        case desc, description
        case start, startTime = "start_time"
        case end, endTime = "end_time"
        case genres
        case channelId, channel_id
        case season
        case episode
        case isNew = "is_new", isLive = "is_live"
    }

    init(id: Int, name: String, subtitle: String?, desc: String?, start: Int, end: Int, genres: [String]?, channelId: Int?, season: Int? = nil, episode: Int? = nil, bannerURL: String? = nil, flaggedNew: Bool = false, flaggedLive: Bool = false) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.desc = desc
        self.start = start
        self.end = end
        self.genres = genres
        self.channelId = channelId
        self.season = season
        self.episode = episode
        self.bannerURL = bannerURL
        self.flaggedNew = flaggedNew
        self.flaggedLive = flaggedLive
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        // ID: try event_id first, then id
        if let eventId = try? container.decode(Int.self, forKey: .eventId) {
            id = eventId
        } else {
            id = try container.decode(Int.self, forKey: .id)
        }

        // Name: try title first, then name
        if let title = try? container.decode(String.self, forKey: .title) {
            name = title
        } else {
            name = try container.decode(String.self, forKey: .name)
        }

        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle)

        // Description: try description first, then desc
        if let description = try? container.decode(String.self, forKey: .description) {
            desc = description
        } else {
            desc = try container.decodeIfPresent(String.self, forKey: .desc)
        }

        // Start time
        if let startTime = try? container.decode(Int.self, forKey: .startTime) {
            start = startTime
        } else {
            start = try container.decode(Int.self, forKey: .start)
        }

        // End time
        if let endTime = try? container.decode(Int.self, forKey: .endTime) {
            end = endTime
        } else {
            end = try container.decode(Int.self, forKey: .end)
        }

        genres = try container.decodeIfPresent([String].self, forKey: .genres)

        if let chId = try? container.decode(Int.self, forKey: .channel_id) {
            channelId = chId
        } else {
            channelId = try container.decodeIfPresent(Int.self, forKey: .channelId)
        }

        season = try container.decodeIfPresent(Int.self, forKey: .season)
        episode = try container.decodeIfPresent(Int.self, forKey: .episode)
        flaggedNew = (try? container.decodeIfPresent(Bool.self, forKey: .isNew)) ?? false
        flaggedLive = (try? container.decodeIfPresent(Bool.self, forKey: .isLive)) ?? false

        let dynamic = try decoder.container(keyedBy: DynamicCodingKey.self)
        bannerURL = Program.decodeFirstString(
            from: dynamic,
            keys: [
                "banner", "banner_url", "series_banner", "series_image",
                "poster", "poster_url", "artwork", "artwork_url",
                "image", "image_url", "thumbnail", "thumbnail_url"
            ]
        )
    }

    private static func decodeFirstString(from container: KeyedDecodingContainer<DynamicCodingKey>, keys: [String]) -> String? {
        for key in keys {
            guard let codingKey = DynamicCodingKey(stringValue: key) else { continue }
            if let value = try? container.decodeIfPresent(String.self, forKey: codingKey),
               !value.isEmpty {
                return value
            }
        }
        return nil
    }
}

nonisolated extension Program {
    static var preview: Program {
        Program(
            id: 12345,
            name: "Sample Show",
            subtitle: "Episode Title",
            desc: "This is a sample program description for preview purposes.",
            start: Int(Date().timeIntervalSince1970),
            end: Int(Date().addingTimeInterval(3600).timeIntervalSince1970),
            genres: ["Drama", "Action"],
            channelId: 1
        )
    }
}
