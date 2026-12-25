//
//  ChannelSources.swift
//  PVR Client
//
//  The streams a channel can play, and the one picked on the Status page
//

import Foundation

struct ChannelSources {
    /// Nil until they are asked for.
    var streams: [ChannelStream]?
    var isSwitching = false
    /// The stream picked here, kept until the server reports it: the proxy
    /// needs a few seconds to restart the source, and the picker would snap
    /// back to the previous stream meanwhile.
    private(set) var pick: (streamId: Int, date: Date)?

    mutating func pick(_ streamId: Int, now: Date = Date()) {
        pick = (streamId, now)
    }

    /// Drops the pick once the server confirms it, or after 20 seconds, so a
    /// failed switch can't pin the picker to the wrong stream.
    mutating func settle(serverStreamId: Int?, now: Date = Date()) {
        guard let pick, serverStreamId == pick.streamId || now.timeIntervalSince(pick.date) > 20 else { return }
        self.pick = nil
    }
}
