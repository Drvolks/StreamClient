//
//  MatchingProgram.swift
//  PVR Client
//
//  A program that matches a topic, or that is going to be recorded
//

import Foundation

nonisolated struct MatchingProgram: Identifiable, Sendable {
    static let scheduledKeyword = "Scheduled"

    let program: Program
    let channel: Channel
    /// The topic or search text the program holds.
    var matchedKeyword = ""

    var id: String { "\(program.id)-\(channel.id)" }
}

nonisolated extension MatchingProgram {
    /// The program that `recording` records. Recordings carry no new / live
    /// flags: they come from `guideProgram`.
    init?(_ recording: Recording, on channel: Channel?, guideProgram: Program?) {
        guard let channel, let start = recording.startTime, let duration = recording.duration else { return nil }
        self.init(
            program: Program(
                id: recording.epgEventId ?? recording.id,
                name: recording.name, subtitle: recording.subtitle, desc: recording.desc,
                start: start, end: start + duration,
                genres: recording.genres, channelId: channel.id,
                season: recording.season, episode: recording.episode,
                flaggedNew: guideProgram?.flaggedNew ?? false,
                flaggedLive: guideProgram?.flaggedLive ?? false
            ),
            channel: channel,
            matchedKeyword: Self.scheduledKeyword
        )
    }
}
