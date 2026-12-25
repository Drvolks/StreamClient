//
//  LiveProgramFetcher.swift
//  PVR Client
//
//  What is on now, for the Top Shelf extension: by keyword or by channel
//

import Foundation

enum LiveProgramFetcher {
    /// Fetch currently airing programs that match any of the given keywords.
    static func fetchCurrentByKeywords(
        config: ServerConfig,
        keywords: [String],
        excludeChannelIds: Set<Int> = [],
        limit: Int = 4
    ) async -> [TopShelfProgram] {
        guard !keywords.isEmpty else { return [] }
        let keywords = keywords.map { $0.lowercased() }
        return await fetchCurrent(config: config, channelIds: nil, excluding: excludeChannelIds, limit: limit) { program in
            let text = [program.name, program.subtitle ?? "", program.desc ?? ""].joined(separator: " ").lowercased()
            return keywords.contains { text.contains($0) }
        }
    }

    /// Fetch currently airing programs for specific channel IDs.
    static func fetchCurrentForChannels(
        config: ServerConfig,
        channelIds: [Int],
        excludeChannelIds: Set<Int> = [],
        limit: Int = 4
    ) async -> [TopShelfProgram] {
        guard !channelIds.isEmpty else { return [] }
        return await fetchCurrent(config: config, channelIds: channelIds, excluding: excludeChannelIds, limit: limit) { _ in true }
    }

    /// The first `limit` programmes on now that match, one per channel.
    /// `channelIds` nil looks at every channel.
    private static func fetchCurrent(
        config: ServerConfig,
        channelIds: [Int]?,
        excluding excludedIds: Set<Int>,
        limit: Int,
        matching isMatch: (Program) -> Bool
    ) async -> [TopShelfProgram] {
        await TopShelfSession.items(from: config, timeout: 30) { session in
            var results: [TopShelfProgram] = []
            var remainingIds = channelIds.map { Set($0).subtracting(excludedIds) }
            var seenIds = excludedIds
            #if DISPATCHERPVR
            let (names, programs) = try await currentPrograms(session)
            for (channelId, program) in programs {
                guard results.count < limit else { break }
                guard !seenIds.contains(channelId), remainingIds?.contains(channelId) != false,
                      program.isCurrentlyAiring, isMatch(program) else { continue }
                seenIds.insert(channelId)
                results.append(TopShelfProgram(
                    programName: program.name, channelId: channelId, channelName: names[channelId] ?? "Channel \(channelId)"
                ))
            }
            #else
            let response: ChannelListResponse = try await session.call("channel.list")
            let channels = response.channels ?? []
            let names = Dictionary(channels.map { ($0.id, $0.name) }) { first, _ in first }
            // Without a channel list, look at 30 channels at most to stay in the time budget
            for channelId in channelIds ?? channels.prefix(30).map(\.id) where !excludedIds.contains(channelId) {
                guard results.count < limit else { break }
                let listings: ProgramListingsResponse? = try? await session.call("channel.listings", ["channel_id": String(channelId)])
                guard let program = listings?.listings?.first(where: { $0.isCurrentlyAiring && isMatch($0) }) else { continue }
                results.append(TopShelfProgram(
                    programName: program.name, channelId: channelId, channelName: names[channelId] ?? "Channel \(channelId)"
                ))
            }
            #endif
            return results
        }
    }

    #if DISPATCHERPVR
    /// Channel names, and the programmes on now in the server's order with
    /// the channel each one airs on.
    private static func currentPrograms(
        _ session: TopShelfSession
    ) async throws -> (names: [Int: String], programs: [(channelId: Int, program: Program)]) {
        async let channelList: [DispatcharrChannel] = session.list("/api/channels/channels/", query: ["page_size": "10000"])
        async let programList = gridPrograms(session)
        let channels = try await channelList
        let programs = try await programList

        let index = await DispatcharrChannelIndex(channels: channels).addingEPGSources(of: channels) { epgDataId in
            let source: DispatcharrEPGData? = try? await session.get("/api/epg/epgdata/\(epgDataId)/")
            return source?.tvgId
        }
        return (
            Dictionary(channels.map { ($0.id, $0.name) }) { first, _ in first },
            programs.compactMap { program in
                guard let channelId = index.channelIds(for: program).first,
                      let program = program.toProgram(channelId: channelId) else { return nil }
                return (channelId, program)
            }
        )
    }

    /// Programs airing now, from the EPG grid (#157). It asks for a one-minute
    /// window; a server that predates windows ignores it and answers its
    /// default now-1h to now+24h, which covers "now" just the same. Falls back
    /// to the full program list when the grid can't be read.
    private static func gridPrograms(_ session: TopShelfSession) async throws -> [DispatcharrProgram] {
        let now = Date()
        if let programs: [DispatcharrProgram] = try? await session.list("/api/epg/grid/", query: [
            "start": now.formatted(.iso8601), "end": now.addingTimeInterval(60).formatted(.iso8601)
        ]) { return programs }
        return try await session.list("/api/epg/programs/", query: ["page_size": "50000"])
    }
    #endif
}
