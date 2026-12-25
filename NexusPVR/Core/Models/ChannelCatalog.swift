//
//  ChannelCatalog.swift
//  PVR Client
//
//  What a server lists besides its guide
//

import Foundation

/// Profiles and groups are nil when the server doesn't have them or couldn't
/// send them: what was loaded before stays.
nonisolated struct ChannelCatalog: Sendable {
    let channels: [Channel]
    var profiles: [ChannelProfile]?
    var groups: [ChannelGroup]?
}
