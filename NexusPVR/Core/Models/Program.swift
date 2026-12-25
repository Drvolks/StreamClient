//
//  Program.swift
//  nextpvr-apple-client
//
//  NextPVR EPG program model
//

import Foundation

nonisolated struct Program: Identifiable, Decodable, Hashable, Sendable {
    let id: Int
    let name: String
    let subtitle: String?
    let desc: String?
    let start: Int // Unix timestamp
    let end: Int   // Unix timestamp
    let genres: [String]?
    let channelId: Int?
    var season: Int?
    var episode: Int?
    var bannerURL: String?
    /// Flagged as new / live by the server's EPG data (Dispatcharr), apart
    /// from any marker in the title. Read `isNew` / `isLiveBroadcast` instead.
    var flaggedNew = false
    var flaggedLive = false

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

    var isCurrentlyAiring: Bool { isAiring(at: Date()) }

    func isAiring(at date: Date) -> Bool {
        startDate <= date && endDate > date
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
}

nonisolated extension Program {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try (try? container.decode(Int.self, forKey: .eventId)) ?? container.decode(Int.self, forKey: .id),
            name: try (try? container.decode(String.self, forKey: .title)) ?? container.decode(String.self, forKey: .name),
            subtitle: try container.decodeIfPresent(String.self, forKey: .subtitle),
            desc: try (try? container.decode(String.self, forKey: .description)) ?? container.decodeIfPresent(String.self, forKey: .desc),
            start: try (try? container.decode(Int.self, forKey: .startTime)) ?? container.decode(Int.self, forKey: .start),
            end: try (try? container.decode(Int.self, forKey: .endTime)) ?? container.decode(Int.self, forKey: .end),
            genres: try container.decodeIfPresent([String].self, forKey: .genres),
            channelId: try (try? container.decode(Int.self, forKey: .channel_id)) ?? container.decodeIfPresent(Int.self, forKey: .channelId),
            season: try container.decodeIfPresent(Int.self, forKey: .season),
            episode: try container.decodeIfPresent(Int.self, forKey: .episode),
            bannerURL: try decoder.artworkURL(),
            flaggedNew: (try? container.decodeIfPresent(Bool.self, forKey: .isNew)) ?? false,
            flaggedLive: (try? container.decodeIfPresent(Bool.self, forKey: .isLive)) ?? false
        )
    }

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
