//
//  Channel.swift
//  nextpvr-apple-client
//
//  NextPVR channel model
//

import Foundation

nonisolated struct Channel: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let number: Int
    var hasIcon = false
    var streamURL: String?
    var groupId: Int?
    /// Every group this channel belongs to (#158). NextPVR channel groups are
    /// many-to-many — a channel can sit in News *and* Local — which the single
    /// `groupId` inherited from Dispatcharr cannot express. Empty on
    /// Dispatcharr, where `groupId` remains the source of truth.
    var groupIds: [Int] = []
    var logoURL: String?
    /// Dispatcharr catch-up (timeshift) capability (#119). Always `false`/`0`
    /// on NextPVR, which has no equivalent server-side archive.
    var isCatchup = false
    var catchupDays = 0

    /// True when the channel is in the group with `groupId`, whichever backend
    /// supplied the membership (#158).
    func isMember(ofGroup groupId: Int) -> Bool {
        self.groupId == groupId || groupIds.contains(groupId)
    }

    /// Returns a copy with catch-up capability replaced (#119) — used to
    /// backfill `isCatchup`/`catchupDays` onto a channel decoded from
    /// Dispatcharr's `summary/` endpoint, whose serializer omits both
    /// fields. See `EPGCache`'s catch-up enrichment pass.
    func withCatchup(isCatchup: Bool, catchupDays: Int) -> Channel {
        var copy = self
        copy.isCatchup = isCatchup
        copy.catchupDays = catchupDays
        return copy
    }

    /// Returns a copy carrying the given group memberships (#158) — used to
    /// backfill NextPVR's name-based groups onto channels decoded from
    /// `channel.list`, whose payload has no group field.
    func withGroupIds(_ groupIds: [Int]) -> Channel {
        var copy = self
        copy.groupIds = groupIds
        return copy
    }
}

nonisolated extension Channel: Decodable {
    enum CodingKeys: String, CodingKey {
        case id = "channelId"
        case name = "channelName"
        case number = "channelNumber"
        case hasIcon = "channelIcon"
        case streamURL = "channelDetails"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(Int.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            number: try container.decodeIfPresent(Int.self, forKey: .number) ?? 0,
            hasIcon: try container.decodeIfPresent(Bool.self, forKey: .hasIcon) ?? false,
            streamURL: try container.decodeIfPresent(String.self, forKey: .streamURL)?.trimmingCharacters(in: .whitespaces)
        )
    }
}
