//
//  M3UPlaylist.swift
//  DispatcherPVR
//
//  Channels, logos and groups read from an M3U playlist
//

import Foundation

nonisolated struct M3UPlaylist {
    private(set) var channels: [Channel] = []
    /// Logo URL by channel id.
    private(set) var logoURLs: [Int: String] = [:]
    /// Proxy stream UUID by channel id.
    private(set) var uuids: [Int: String] = [:]
    /// Groups from `group-title`, numbered in the order they first appear.
    private(set) var groups: [ChannelGroup] = []

    init(parsing content: String) throws {
        let namePattern = try NSRegularExpression(pattern: #"#EXTINF:[^,]*,(.*)"#)
        let attributePattern = try NSRegularExpression(pattern: #"(\w[\w-]*)="([^"]*)""#)
        let lines = content.components(separatedBy: .newlines)

        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            guard line.hasPrefix("#EXTINF:") else { continue }

            func capture(_ group: Int, of match: NSTextCheckingResult) -> String? {
                Range(match.range(at: group), in: line).map { String(line[$0]) }
            }
            let fullRange = NSRange(line.startIndex..., in: line)
            let name = namePattern.firstMatch(in: line, range: fullRange).flatMap { capture(1, of: $0) } ?? ""
            var attributes: [String: String] = [:]
            for match in attributePattern.matches(in: line, range: fullRange) {
                if let key = capture(1, of: match) { attributes[key] = capture(2, of: match) }
            }

            // Find stream URL (next non-# non-empty line)
            var streamURL: String?
            while index < lines.count, streamURL == nil {
                let next = lines[index].trimmingCharacters(in: .whitespaces)
                index += 1
                if !next.isEmpty, !next.hasPrefix("#") { streamURL = next }
            }
            addChannel(name: name, attributes: attributes, streamURL: streamURL)
        }
    }

    private mutating func addChannel(name: String, attributes: [String: String], streamURL: String?) {
        let number = attributes["tvg-chno"].flatMap { Int($0) } ?? attributes["tvg-id"].flatMap { Int($0) } ?? channels.count + 1
        let logo = attributes["tvg-logo"]

        // Extract UUID from proxy stream URL if available
        if let streamURL, let prefix = streamURL.range(of: "/proxy/ts/stream/") {
            uuids[number] = String(streamURL[prefix.upperBound...])
        }
        if let logo, !logo.isEmpty { logoURLs[number] = logo }

        channels.append(Channel(
            id: number,
            name: attributes["tvg-name"] ?? name,
            number: number,
            hasIcon: logo?.isEmpty == false,
            streamURL: streamURL,
            groupId: attributes["group-title"].flatMap { groupId(titled: $0) },
            logoURL: logo
        ))
    }

    private mutating func groupId(titled title: String) -> Int? {
        guard !title.isEmpty else { return nil }
        if let known = groups.first(where: { $0.name == title }) { return known.id }
        groups.append(ChannelGroup(id: groups.count + 1, name: title))
        return groups.count
    }
}
