//
//  DispatcherClient+OutputEndpoints.swift
//  DispatcherPVR
//
//  Channels and EPG from the M3U, Xtream Codes and XMLTV outputs, for
//  streamer accounts without REST access
//

import Foundation

extension DispatcherClient {
    private func outputData(_ url: URL?) async throws -> Data {
        guard let url else { throw PVRClientError.invalidResponse }
        let (data, response) = try await connection.data(from: url)
        guard response.isHTTPSuccess else { throw PVRClientError.invalidResponse }
        return data
    }

    /// Fetch channels from the unauthenticated M3U output endpoint
    func getChannelsFromM3U() async throws -> [Channel] {
        let start = CFAbsoluteTimeGetCurrent()
        let data = try await outputData(connection.url("/output/m3u?tvg_id_source=channel_number"))
        guard let content = String(data: data, encoding: .utf8) else { throw PVRClientError.invalidResponse }

        let playlist = try M3UPlaylist(parsing: content)
        channelLogoURLs = playlist.logoURLs
        channelIndex.uuids = playlist.uuids
        outputChannelGroups = playlist.groups
        print("[Dispatcharr] Parsed \(playlist.channels.count) channels from M3U in \(milliseconds(since: start))ms")
        return playlist.channels
    }

    /// Fetch channels from the XC live streams API
    func getChannelsFromXC() async throws -> [Channel] {
        let start = CFAbsoluteTimeGetCurrent()
        let streams = try JSONDecoder().decode([XCLiveStream].self, from: try await outputData(xcURL(action: "get_live_streams")))

        channelLogoURLs = [:]
        let channels = streams.map { stream in
            let icon = stream.streamIcon?.nonEmpty
            channelLogoURLs[stream.streamId] = icon
            return Channel(
                id: stream.streamId,
                name: stream.name,
                number: stream.num,
                hasIcon: icon != nil,
                streamURL: nil,
                groupId: stream.categoryId.flatMap { Int($0) },
                logoURL: stream.streamIcon
            )
        }

        // Fetch categories for group names. Non-fatal: groups just won't have names.
        let categories = try? JSONDecoder().decode([XCCategory].self, from: try await outputData(xcURL(action: "get_live_categories")))
        outputChannelGroups = (categories ?? []).compactMap { category in
            Int(category.categoryId).map { ChannelGroup(id: $0, name: category.categoryName) }
        }

        print("[Dispatcharr] Parsed \(channels.count) channels from XC API in \(milliseconds(since: start))ms")
        return channels
    }

    /// Fetch EPG data from the XMLTV output endpoint
    func getAllListingsFromEPG(channels: [Channel]) async throws -> [Int: [Program]] {
        let start = CFAbsoluteTimeGetCurrent()
        let data = try await outputData(connection.url("/output/epg?tvg_id_source=channel_number"))
        // Build channel number lookup from the channels array
        let channelNumberToId: [String: Int] = Dictionary(
            channels.map { (String($0.number), $0.id) },
            uniquingKeysWith: { first, _ in first }
        )

        // Parsing is CPU-heavy (multi-MB XML, hundreds of thousands of allocations).
        // Run on a background executor so the main actor stays responsive.
        let programs = await Task.detached(priority: .userInitiated) { () -> [Int: [Program]] in
            let delegate = XMLTVParserDelegate(channelNumberToId: channelNumberToId)
            let parser = XMLParser(data: data)
            parser.delegate = delegate
            parser.parse()
            return delegate.programs
        }.value

        print("[Dispatcharr] Parsed \(programs.values.reduce(0) { $0 + $1.count }) programs from XMLTV in \(milliseconds(since: start))ms")
        return programs
    }
}
