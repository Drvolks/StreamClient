//
//  DemoDataProvider.swift
//  PVR Client
//
//  What the clients answer when the server host is "demo"
//

import Foundation

enum DemoDataProvider {
    static let channels: [Channel] = [
        Channel(id: 1001, name: "SportsCenter HD", number: 1, hasIcon: true, groupId: 1),
        Channel(id: 1002, name: "News 24/7", number: 2, hasIcon: true, groupId: 2),
        Channel(id: 1003, name: "Hockey Night", number: 3, hasIcon: true, groupId: 1),
        Channel(id: 1004, name: "The Movie Channel", number: 4, hasIcon: true, groupId: 3),
        Channel(id: 1005, name: "Comedy Gold", number: 5, hasIcon: true, groupId: 3),
        Channel(id: 1006, name: "Nature & Discovery", number: 6, hasIcon: true, groupId: 4),
        Channel(id: 1007, name: "Premier League TV", number: 7, hasIcon: true, groupId: 1),
        Channel(id: 1008, name: "Breaking News Now", number: 8, hasIcon: true, groupId: 2),
        Channel(id: 1009, name: "Sci-Fi Universe", number: 9, hasIcon: true, groupId: 3),
        Channel(id: 1010, name: "Food Network Plus", number: 10, hasIcon: true, groupId: 4),
        Channel(id: 1011, name: "Classic TV", number: 11, hasIcon: true, groupId: 3),
        Channel(id: 1012, name: "Kids & Family", number: 12, hasIcon: true, groupId: 5),
        Channel(id: 1013, name: "Music Television", number: 13, hasIcon: true, groupId: 3),
        Channel(id: 1014, name: "True Crime", number: 14, hasIcon: true, groupId: 4),
        Channel(id: 1015, name: "Travel & Adventure", number: 15, hasIcon: true, groupId: 4),
        Channel(id: 1016, name: "History Channel", number: 16, hasIcon: true, groupId: 4),
        Channel(id: 1017, name: "Public Broadcasting", number: 17, hasIcon: true, groupId: 5),
    ]

    static let channelProfiles: [ChannelProfile] = [
        ChannelProfile(id: 1, name: "Sports", channels: [1001, 1003, 1007]),
        ChannelProfile(id: 2, name: "News & Info", channels: [1002, 1008, 1017]),
        ChannelProfile(id: 3, name: "Entertainment", channels: [1004, 1005, 1009, 1011, 1013]),
    ]

    static let channelGroups: [ChannelGroup] = [
        ChannelGroup(id: 1, name: "Sports"),
        ChannelGroup(id: 2, name: "News"),
        ChannelGroup(id: 3, name: "Entertainment"),
        ChannelGroup(id: 4, name: "Documentary & Lifestyle"),
        ChannelGroup(id: 5, name: "Family"),
    ]

    /// The groups the way NextPVR reports them, apart from the channels (#158).
    static let channelGroupCatalog = ChannelGroupCatalog(
        groups: channelGroups,
        channelIdsByGroupId: Dictionary(uniqueKeysWithValues: channelGroups.map { group in
            (group.id, channels.filter { $0.groupId == group.id }.map(\.id))
        })
    )

    static let keywords: [String] = ["Hockey", "Ironing", "Cat Videos"]

    // MARK: - Listings

    /// A channel's programs of one day, from midnight to midnight.
    static func listings(for channelId: Int, on date: Date) -> [Program] {
        guard let templates = DemoSchedule.templates[channelId] else { return [] }
        let day = EPGDayWindows.day(containing: date)
        let today = Calendar.current.startOfDay(for: Date())
        let dayOffset = Calendar.current.dateComponents([.day], from: today, to: day.start).day ?? 0

        var programs: [Program] = []
        var start = day.start
        while start < day.end {
            let template = templates[programs.count % templates.count]
            let end = start.addingTimeInterval(TimeInterval(template.minutes * 60))
            programs.append(Program(
                // The same at every launch, and unique across channels and days.
                id: channelId * 100_000 + (dayOffset + 1000) * 1000 + programs.count,
                name: template.name, subtitle: template.subtitle, desc: template.desc,
                start: Int(start.timeIntervalSince1970), end: Int(min(end, day.end).timeIntervalSince1970),
                genres: template.genres, channelId: channelId
            ))
            start = end
        }
        return programs
    }

    /// From yesterday through tomorrow.
    static func listings(for channelId: Int) -> [Program] {
        (-1...1).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Date()) }
            .flatMap { listings(for: channelId, on: $0) }
    }

    static func allListings(for channels: [Channel]) -> ProgramListings {
        Dictionary(channels.map { ($0.id, listings(for: $0.id)) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - Media

    static func channelIconURL(channelId: Int) -> URL? {
        image("demo_icon_\(channelId)")
    }

    static func recordingArtworkURL(recordingId: Int, fanart: Bool) -> URL? {
        let recordings = recordings()
        let recording = (recordings.completed + recordings.scheduled).first { $0.id == recordingId }
        guard let name = recording?.name.lowercased() else { return nil }
        if name.contains("the quantum detective") {
            return image(fanart ? "demo_series_quantum_fanart" : "demo_series_quantum_poster")
        }
        if name.contains("stand-up spotlight") {
            return image(fanart ? "demo_series_spotlight_fanart" : "demo_series_spotlight_image")
        }
        return nil
    }

    private static func image(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "png")
    }

    static var demoVideoURL: URL {
        guard let url = Bundle.main.url(forResource: "demo", withExtension: "mp4") else {
            fatalError("demo.mp4 missing from app bundle")
        }
        return url
    }
}
