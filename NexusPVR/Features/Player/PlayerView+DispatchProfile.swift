//
//  PlayerView+DispatchProfile.swift
//  nextpvr-apple-client
//
//  The Dispatcharr M3U profile the stream uses, for the Video panel
//

import Foundation
import SwiftUI

#if DISPATCHERPVR
extension PlayerView {
    // Streamer/output-only users don't have access to /proxy/ts/status.
    private var canQueryProxyStatus: Bool {
        appState.userLevel >= 1 && !client.useOutputEndpoints
    }

    func followDispatchProfile() async {
        while !Task.isCancelled {
            dispatchProfileBadge = nil
            guard canQueryProxyStatus else { return }
            // Stream status can lag behind player start, so retry briefly.
            for attempt in 0..<5 {
                dispatchProfileBadge = await loadProfile()
                if dispatchProfileBadge != nil { break }
                if attempt < 4 { try? await Task.sleep(for: .seconds(1)) }
            }
            try? await Task.sleep(for: .seconds(8))
        }
    }

    private func loadProfile() async -> String? {
        guard let channels = try? await client.getProxyStatus().channels, !channels.isEmpty else { return nil }
        // Prefer active channels only when available.
        let active = channels.filter { $0.state.lowercased() == "active" }
        let candidates = active.isEmpty ? channels : active

        // Dispatcharr 0.24.0 stopped sending m3u_profile_name; resolve id → name client-side.
        await client.ensureM3UProfileNamesLoaded()

        let names = [appState.nowPlaying?.channelName, appState.nowPlaying?.title, playing.title]
            .compactMap { $0.map(Self.normalized)?.nonEmpty }
        let match = candidates.first { channel in
            let name = Self.normalized(channel.displayName)
            return !name.isEmpty && names.contains { name.contains($0) || $0.contains(name) }
        }
        // If only one active stream exists, use its profile as a fallback.
        return (match ?? (candidates.count == 1 ? candidates[0] : nil))?
            .profileLabel(nameLookup: { [client] in client.m3uProfileName(forId: $0) })
    }

    private static func normalized(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: "default", with: "")
            .components(separatedBy: .alphanumerics.inverted)
            .joined()
    }
}
#endif
