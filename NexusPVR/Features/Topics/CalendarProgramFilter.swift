//
//  CalendarProgramFilter.swift
//  NexusPVR
//
//  Which programs the Calendar shows: a topic (or all of them, or the
//  "Scheduled" pseudo-topic), optionally narrowed to the programs that are
//  scheduled to be recorded.
//

import Foundation

nonisolated struct CalendarProgramFilter: Equatable, Sendable {
    /// The topic keyword to show; empty means every topic.
    var keyword: String = ""
    /// Only show programs scheduled to be recorded (or recording now).
    var scheduledOnly = false

    /// - Parameter scheduledProgramIds: EPG event ids of the scheduled and
    ///   in-progress recordings.
    func apply(to programs: [MatchingProgram], scheduledProgramIds: Set<Int>) -> [MatchingProgram] {
        let shown: [MatchingProgram]
        if !keyword.isEmpty {
            shown = programs.filter { $0.matchedKeyword == keyword }
        } else {
            shown = Self.deduplicated(programs)
        }
        guard scheduledOnly else { return shown }
        return shown.filter { Self.isScheduled($0, scheduledProgramIds: scheduledProgramIds) }
    }

    /// Entries built from the recordings list are scheduled by definition;
    /// a topic match is when its EPG event has a recording.
    static func isScheduled(_ item: MatchingProgram, scheduledProgramIds: Set<Int>) -> Bool {
        item.matchedKeyword == MatchingProgram.scheduledKeyword
            || scheduledProgramIds.contains(item.program.id)
    }

    /// "All" topics: a program that is both a topic match and a scheduled
    /// recording keeps only its topic entry (and colour).
    static func deduplicated(_ programs: [MatchingProgram]) -> [MatchingProgram] {
        let topicIds = Set(
            programs.filter { $0.matchedKeyword != MatchingProgram.scheduledKeyword }.map(\.program.id)
        )
        return programs.filter {
            !($0.matchedKeyword == MatchingProgram.scheduledKeyword && topicIds.contains($0.program.id))
        }
    }
}
