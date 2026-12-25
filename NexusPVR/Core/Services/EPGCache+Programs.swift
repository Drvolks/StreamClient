//
//  EPGCache+Programs.swift
//  PVR Client
//
//  Finding programs in the guide
//

import Foundation

extension EPGCache {
    func programs(for channelId: Int, on date: Date) -> [Program] {
        let day = EPGDayWindows.day(containing: date)
        return epg[channelId, default: []].filter { $0.endDate > day.start && $0.startDate < day.end }
    }

    func currentProgram(for channel: Channel, at date: Date = Date()) -> Program? {
        epg[channel.id]?.first { $0.isAiring(at: date) }
    }

    /// The loaded guide program a recording was made from.
    func program(recordedBy recording: Recording) -> Program? {
        recording.channelId.flatMap { epg[$0] }?.airing(recordedBy: recording)
    }

    /// The programs that hold `query`: those to come by start, then the past ones.
    func searchPrograms(query: String) async -> [MatchingProgram] {
        let now = Date()
        let matches = await epg.matching([query], on: channelMap)
        return matches.filter { $0.program.endDate > now } + matches.filter { $0.program.endDate <= now }
    }

    /// The programs to come that hold one of `keywords`, by start, along with
    /// those catch-up can still play when `includesCatchup`.
    func matchingPrograms(keywords: [String], includesCatchup: Bool = false) async -> [MatchingProgram] {
        let now = Date()
        return await epg.matching(keywords, on: channelMap) { program, channel in
            program.endDate > now || includesCatchup && channel.hasCatchup(of: program)
        }
    }
}
