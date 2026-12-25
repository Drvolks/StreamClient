//
//  VODStream.swift
//  DispatcherPVR
//
//  One source of an On Demand title: the same movie or series can come from
//  several M3U accounts, or several streams of one account. Listed by
//  `/api/vod/movies|series/<id>/providers/`; the player asks for one with
//  `stream_id` / `m3u_account_id` on the proxy URL.
//

import Foundation

nonisolated struct VODStream: Identifiable, Hashable, Sendable {
    /// The relation's id on the server.
    let id: Int
    let accountId: Int
    let accountName: String
    /// The provider's stream id. Movies and episodes have one; a series
    /// relation doesn't, and is chosen by account instead.
    var streamId: String?
    /// "1080p", "4K", a bitrate, whatever the server could tell.
    var quality: String?

    /// As Dispatcharr's web UI shows it: "Strong (remy) - 1080p (Stream 771230)".
    var label: String {
        var text = accountName
        if let quality { text += " - \(quality)" }
        if let streamId { text += " (Stream \(streamId))" }
        return text
    }

    /// What the proxy reads to play this source: the stream when there is
    /// one (with its account, for the server's stricter lookup), else the
    /// account.
    var queryItems: [URLQueryItem] {
        var items: [URLQueryItem] = []
        if let streamId {
            items.append(URLQueryItem(name: "stream_id", value: streamId))
        }
        items.append(URLQueryItem(name: "m3u_account_id", value: String(accountId)))
        return items
    }
}

nonisolated extension VODStream: Decodable {
    enum CodingKeys: String, CodingKey {
        case id
        case account = "m3u_account"
        case streamId = "stream_id"
        case qualityInfo = "quality_info"
    }

    private struct Account: Decodable {
        let id: Int
        let name: String?
    }

    private struct QualityInfo: Decodable {
        let quality: String?
        let resolution: String?
        let bitrate: String?
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let account = try container.decode(Account.self, forKey: .account)
        let info = try? container.decodeIfPresent(QualityInfo.self, forKey: .qualityInfo)
        self.init(
            id: try container.decode(Int.self, forKey: .id),
            accountId: account.id,
            accountName: account.name?.nonEmpty ?? "Account \(account.id)",
            streamId: container.lenientString(forKey: .streamId),
            quality: [info?.quality, info?.resolution, info?.bitrate].lazy.compactMap { $0?.nonBlank }.first
        )
    }
}
