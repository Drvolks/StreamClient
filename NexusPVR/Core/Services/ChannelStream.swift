//
//  ChannelStream.swift
//  DispatcherPVR
//
//  A stream assigned to a Dispatcharr channel (a selectable source)
//

import Foundation

nonisolated struct ChannelStream: Identifiable, Sendable, Hashable {
    let id: Int
    let name: String?
    /// Id of the M3U account the stream comes from, when it isn't a custom stream.
    let m3uAccountId: Int?
    var isStale: Bool?

    var displayName: String {
        if let name, !name.isEmpty { return name }
        return "Stream #\(id)"
    }

    /// User-facing label matching the web app: `Stream name [M3U account]`.
    /// `accountNameLookup` resolves `m3u_account` ids to names (see `M3UAccount`).
    func label(accountNameLookup: ((Int) -> String?)?) -> String {
        guard let m3uAccountId else { return displayName }
        let account = accountNameLookup?(m3uAccountId) ?? "M3U #\(m3uAccountId)"
        return "\(displayName) [\(account)]"
    }
}

nonisolated extension ChannelStream: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, name
        case m3uAccount = "m3u_account"
        case isStale = "is_stale"
    }

    private struct NestedID: Decodable {
        let id: Int
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = container.lenientInt(forKey: .id) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Unparsable stream id")
        }
        self.init(
            id: id,
            name: try container.decodeIfPresent(String.self, forKey: .name),
            // m3u_account is normally a primary key, but can be nested or absent
            // (custom streams have no account).
            m3uAccountId: container.lenientInt(forKey: .m3uAccount)
                ?? (try? container.decode(NestedID.self, forKey: .m3uAccount))?.id,
            isStale: try? container.decodeIfPresent(Bool.self, forKey: .isStale)
        )
    }
}
