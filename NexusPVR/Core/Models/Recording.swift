//
//  Recording.swift
//  nextpvr-apple-client
//
//  NextPVR recording model
//

import Foundation

nonisolated struct Recording: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    var subtitle: String?
    var desc: String?
    var startTime: Int? // Unix timestamp
    var duration: Int?  // seconds
    var channel: String?
    var channelId: Int?
    var status: String?
    var file: String?
    var recurring: Int?
    var recurringParent: Int?
    var epgEventId: Int?
    var size: Int64?
    var quality: String?
    var genres: [String]?
    var playbackPosition: Int?  // Resume position in seconds
    var prePadding: Int?   // Minutes before program start
    var postPadding: Int?  // Minutes after program end
    var season: Int?
    var episode: Int?
    var seriesBannerURL: String?

    var isNew: Bool {
        name.contains(EPGTitleMarkers.new)
    }

    /// Whether the recorded program was marked "ᴸᶦᵛᵉ" in the guide.
    var isLiveBroadcast: Bool {
        EPGTitleMarkers.isLive(name)
    }

    var cleanName: String {
        EPGTitleMarkers.clean(name)
    }

    /// The episode's own title: the subtitle without any "S01E02" pattern, or
    /// nil when there isn't one. Series recordings are named after the series,
    /// so this is what tells their episodes apart.
    var episodeTitle: String? {
        guard let subtitle = subtitle?.trimmingCharacters(in: .whitespacesAndNewlines),
              !subtitle.isEmpty else { return nil }
        let cleaned = SeriesInfo.stripPattern(from: subtitle).trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    var startDate: Date? {
        guard let startTime else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(startTime))
    }

    var endDate: Date? {
        guard let startDate, let duration else { return nil }
        return startDate.addingTimeInterval(TimeInterval(duration))
    }

    var durationMinutes: Int? {
        guard let duration else { return nil }
        return duration / 60
    }

    var isWatched: Bool {
        guard let position = playbackPosition,
              let duration,
              duration > 0,
              position > 0 else {
            return false
        }
        return Double(position) / Double(duration) >= 0.9
    }

    /// True if the recording has any saved playback position (partially or fully watched).
    var hasResumePosition: Bool {
        guard let position = playbackPosition else { return false }
        return position > 10 // Ignore trivial positions from accidental plays
    }

    /// Total recording duration including pre/post padding, in seconds
    var totalRecordingDuration: Int? {
        guard let duration else { return nil }
        let pre = (prePadding ?? 0) * 60
        let post = (postPadding ?? 0) * 60
        return duration + pre + post
    }

    /// Actual recording start time including pre-padding
    var recordingStartTime: Int? {
        guard let startTime else { return nil }
        let pre = (prePadding ?? 0) * 60
        return startTime - pre
    }

    /// The rule of the series it belongs to, on a server that has them.
    var seriesRuleId: Int? {
        [recurringParent, recurring].compactMap(\.self).first { $0 != 0 }
    }

    var recordingStatus: RecordingStatus {
        guard let status else { return .pending }
        return RecordingStatus(rawValue: status.lowercased()) ?? .pending
    }

    var seriesInfo: SeriesInfo? {
        if let season, let episode, season > 0, episode > 0 {
            return SeriesInfo(season: season, episode: episode, seriesName: name)
        }
        return SeriesInfo.parse(name: name, subtitle: subtitle, desc: desc)
    }

    var fileSizeFormatted: String? {
        guard let size else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: size)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case subtitle
        case desc
        case startTime
        case duration
        case channel
        case channelId
        case status
        case file
        case recurring
        case recurringParent
        case epgEventId
        case size
        case quality
        case genres
        case playbackPosition
        case prePadding
        case postPadding
        case season
        case episode
        case seriesBannerURL = "series_banner_url"
    }
}

nonisolated extension Recording {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys) throws -> T? { try container.decodeIfPresent(T.self, forKey: key) }
        self.init(
            id: try container.decode(Int.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            subtitle: try value(.subtitle), desc: try value(.desc),
            startTime: try value(.startTime), duration: try value(.duration),
            channel: try value(.channel), channelId: try value(.channelId),
            status: try value(.status), file: try value(.file),
            recurring: (try? value(.recurring)) ?? container.lenientBool(forKey: .recurring).map { $0 ? 1 : 0 },
            recurringParent: try value(.recurringParent), epgEventId: try value(.epgEventId),
            size: try value(.size), quality: try value(.quality), genres: try value(.genres),
            playbackPosition: try value(.playbackPosition),
            prePadding: try value(.prePadding), postPadding: try value(.postPadding),
            season: try value(.season), episode: try value(.episode),
            seriesBannerURL: try (value(.seriesBannerURL) as String?)?.nonEmpty ?? decoder.artworkURL()
        )
    }

    static var preview: Recording {
        Recording(
            id: 1,
            name: "Sample Recording",
            subtitle: "Episode 1",
            desc: "A sample recording for preview purposes.",
            startTime: Int(Date().addingTimeInterval(-3600).timeIntervalSince1970),
            duration: 3600,
            channel: "ABC",
            channelId: 1,
            status: "Ready",
            file: "/recordings/sample.ts",
            recurring: 0,
            recurringParent: nil,
            epgEventId: 12345,
            size: 2_500_000_000,
            quality: "HD",
            genres: ["Drama"]
        )
    }
}
