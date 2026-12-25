//
//  ProgramListings.swift
//  PVR Client
//
//  Programs by channel id
//

import Foundation

typealias ProgramListings = [Int: [Program]]

nonisolated extension ProgramListings {
    var programCount: Int { values.reduce(0) { $0 + $1.count } }

    /// When the oldest program starts.
    var earliestStart: Date? {
        values.lazy.joined().map(\.start).min().map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    /// These listings with `other`'s programs added, skipping those already
    /// here by id — a program spanning midnight comes back with both of its
    /// days — and keeping each channel sorted by start.
    func adding(_ other: ProgramListings) -> ProgramListings {
        var merged = self
        for (channelId, programs) in other where !programs.isEmpty {
            var seen = Set(self[channelId, default: []].map(\.id))
            merged[channelId, default: []] += programs.filter { seen.insert($0.id).inserted }
            merged[channelId]?.sort { $0.start < $1.start }
        }
        return merged
    }

    /// The programs that hold one of `keywords`, by start. Runs off the main
    /// actor: a guide holds tens of thousands of programs.
    @concurrent
    func matching(
        _ keywords: [String],
        on channels: [Int: Channel],
        where isIncluded: @Sendable (Program, Channel) -> Bool = { _, _ in true }
    ) async -> [MatchingProgram] {
        var matches: [MatchingProgram] = []
        for (channelId, programs) in self {
            guard !Task.isCancelled else { return [] }
            guard let channel = channels[channelId] else { continue }
            for program in programs where isIncluded(program, channel) {
                guard let keyword = TopicMatcher.matchedKeyword(for: program, in: keywords) else { continue }
                matches.append(MatchingProgram(program: program, channel: channel, matchedKeyword: keyword))
            }
        }
        return matches.sorted { $0.program.start < $1.program.start }
    }
}

nonisolated extension [Program] {
    /// The program `recording` was made from. The event id is tried first,
    /// but servers renumber programs when they refresh the guide (and may
    /// reuse an id), so the name must agree in every case.
    func airing(recordedBy recording: Recording) -> Program? {
        guard let start = recording.startTime, let duration = recording.duration else { return nil }
        let candidates = filter { $0.name == recording.name && $0.start < start + duration && $0.end > start }
        return candidates.first { $0.id == recording.epgEventId }
            ?? candidates.min { abs($0.start - start) < abs($1.start - start) }
    }
}
