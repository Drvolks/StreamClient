//
//  DispatcharrChannelIndex.swift
//  DispatcherPVR
//
//  Lookups between Dispatcharr channel ids, EPG ids, logos and stream UUIDs
//

import Foundation

nonisolated struct DispatcharrChannelIndex: Sendable {
    /// Maps tvg_id (e.g. "TSN1.ca") → channel ids for EPG lookups.
    /// Multiple live-event channels can share the same dummy EPG source/tvg_id.
    private(set) var channelIdsByTvgId: [String: [Int]] = [:]
    /// Maps Dispatcharr epg_data_id → channel ids for dummy-source EPG lookups.
    private(set) var channelIdsByEPGDataId: [Int: [Int]] = [:]
    /// Maps channel id → logo id for icon URLs
    private(set) var logoIds: [Int: Int] = [:]
    /// Maps channel id → UUID for stream URLs
    var uuids: [Int: String] = [:]
    /// Maps channel UUID → channel id. The proxy status API reports UUIDs, while the
    /// channel REST endpoints take ids, so stream switching needs the reverse lookup.
    private(set) var channelIdsByUUID: [String: Int] = [:]

    init(channelIdsByTvgId: [String: [Int]] = [:], channelIdsByEPGDataId: [Int: [Int]] = [:], logoIds: [Int: Int] = [:]) {
        self.channelIdsByTvgId = channelIdsByTvgId
        self.channelIdsByEPGDataId = channelIdsByEPGDataId
        self.logoIds = logoIds
    }

    init(channels: [DispatcharrChannel]) {
        for channel in channels {
            add(tvgId: channel.tvgId, for: channel.id)
            if let epgDataId = channel.epgDataId {
                channelIdsByEPGDataId[epgDataId, default: []].appendIfMissing(channel.id)
            }
            logoIds[channel.id] = channel.logoId
            add(uuid: channel.uuid, for: channel.id)
            add(tvgId: channel.uuid, for: channel.id)
        }
    }

    mutating func add(tvgId: String?, for channelId: Int) {
        guard let tvgId, !tvgId.isEmpty else { return }
        channelIdsByTvgId[tvgId, default: []].appendIfMissing(channelId)
    }

    mutating func add(uuid: String?, for channelId: Int) {
        guard let uuid, !uuid.isEmpty else { return }
        uuids[channelId] = uuid
        channelIdsByUUID[uuid] = channelId
    }

    /// Also indexes the tvg_id of each channel's EPG source, which may differ
    /// from the channel's own (e.g. "CBCNews.ca" vs "CBCNewsNetwork.ca").
    func addingEPGSources(
        of channels: [DispatcharrChannel], tvgId: @escaping @Sendable (Int) async -> String?
    ) async -> Self {
        let mapped = channels.compactMap { channel in channel.epgDataId.map { (channel.id, $0) } }
        let resolved = await mapped.concurrentMap(limit: 20) { ($0.0, await tvgId($0.1)) }
        var index = self
        for (channelId, tvgId) in resolved { index.add(tvgId: tvgId, for: channelId) }
        return index
    }

    /// The channels a programme airs on: its own, else those sharing its EPG
    /// source, else those sharing its tvg_id.
    func channelIds(for program: DispatcharrProgram) -> [Int] {
        if let directId = program.channel { return [directId] }
        if let epgDataId = program.epgDataId, let ids = channelIdsByEPGDataId[epgDataId], !ids.isEmpty { return ids }
        if let tvgId = program.tvgId, !tvgId.isEmpty { return channelIdsByTvgId[tvgId] ?? [] }
        return []
    }
}
