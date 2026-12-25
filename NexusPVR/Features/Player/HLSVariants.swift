//
//  HLSVariants.swift
//  nextpvr-apple-client
//
//  Picks what to play from an HLS master playlist mpv could not open
//

import Foundation

nonisolated enum HLSVariants {
    /// Prefer a conservative bitrate for unstable live HLS. In practice this is
    /// often much more resilient than forcing the top variant.
    private static let conservativeBandwidth = 2_500_000

    /// The playlist's variants, best first, without those that don't answer
    /// (unless none does).
    static func playable(from masterURL: URL) async -> [URL] {
        guard let playlist = await text(at: masterURL) else { return [] }
        let variants = ordered(in: playlist, at: masterURL)
        var reachable: [URL] = []
        for url in variants where await text(at: url, timeout: 4)?.contains("#EXTINF") == true {
            reachable.append(url)
        }
        return reachable.isEmpty ? variants : reachable
    }

    private static func text(at url: URL, timeout: TimeInterval = 60) async -> String? {
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: timeout)),
              (200..<400).contains(response.httpStatus ?? 0) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// AVC variants come first: the best one under the conservative bitrate,
    /// then the others from the lowest bitrate up. Without any, the most likely
    /// to play.
    static func ordered(in playlist: String, at masterURL: URL) -> [URL] {
        var variants: [(url: URL, score: Int, bandwidth: Int)] = []
        var attributes: [String: String]?
        for line in playlist.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                attributes = Self.attributes(in: line)
            } else if let found = attributes, !line.isEmpty, !line.hasPrefix("#") {
                attributes = nil
                guard let url = URL(string: line, relativeTo: masterURL)?.absoluteURL else { continue }
                let codecs = found["CODECS"]?.lowercased() ?? ""
                var score = codecs.contains("avc1") ? 100 : 0
                if ["hvc1", "hev1", "av01"].contains(where: codecs.contains) { score -= 100 }
                if codecs.contains("mp4a") { score += 10 }
                // An unknown bitrate goes after the known ones.
                let bandwidth = found["BANDWIDTH"].flatMap(Int.init) ?? 0
                variants.append((url, score, bandwidth > 0 ? bandwidth : .max))
            }
        }

        let avc = variants.filter { $0.score > 0 }
        let ascending = (avc.isEmpty ? variants : avc).sorted {
            avc.isEmpty && $0.score != $1.score ? $0.score > $1.score : $0.bandwidth < $1.bandwidth
        }
        let best = avc.filter { $0.bandwidth <= conservativeBandwidth }.max { $0.bandwidth < $1.bandwidth }
        var seen: Set<URL> = []
        return ([best].compactMap(\.self) + ascending).map(\.url).filter { seen.insert($0).inserted }
    }

    /// `KEY=value` and `KEY="quoted, value"` pairs of a playlist tag.
    private static func attributes(in tag: String) -> [String: String] {
        var result: [String: String] = [:]
        for match in tag.matches(of: #/([A-Z0-9-]+)=(?:"([^"]*)"|([^,]*))/#) {
            result[String(match.1)] = String(match.2 ?? match.3 ?? "")
        }
        return result
    }

    /// Some feeds name a backup mirror by adding "-b" to a path segment.
    static func primaryMirror(of url: URL) -> URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        components.path = "/" + components.path.split(separator: "/")
            .map { $0.count > 2 && $0.hasSuffix("-b") ? $0.dropLast(2) : $0 }
            .joined(separator: "/")
        return components.url
    }
}
