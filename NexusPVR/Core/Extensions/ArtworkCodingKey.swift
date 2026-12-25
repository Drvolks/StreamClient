//
//  ArtworkCodingKey.swift
//  PVR Client
//
//  Finding a programme image under any of the names servers use
//

import Foundation

nonisolated struct ArtworkCodingKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(_ name: String) { stringValue = name }
    init?(stringValue: String) { self.init(stringValue) }
    init?(intValue: Int) { nil }

    static let all = [
        "banner", "banner_url", "series_banner", "series_image", "poster", "poster_url",
        "artwork", "artwork_url", "image", "image_url", "thumbnail", "thumbnail_url"
    ].map(Self.init)
}

nonisolated extension Decoder {
    /// The first image named on this object.
    func artworkURL() throws -> String? {
        let container = try container(keyedBy: ArtworkCodingKey.self)
        return ArtworkCodingKey.all.lazy
            .compactMap { try? container.decodeIfPresent(String.self, forKey: $0) }
            .first { !$0.isEmpty }
    }
}

nonisolated extension Encoder {
    func encodeArtworkURL(_ url: String?, as name: String) throws {
        guard let url else { return }
        var container = container(keyedBy: ArtworkCodingKey.self)
        try container.encode(url, forKey: ArtworkCodingKey(name))
    }
}
