//
//  Fixtures.swift
//  PVR ClientTests
//
//  Programs and recordings with only what a test is about
//

import Foundation
import Testing
@testable import NextPVR

extension Program {
    static func fixture(
        id: Int = 1, name: String = "Show", start: Date, minutes: Double = 60, channelId: Int = 1
    ) -> Program {
        Program(
            id: id, name: name, subtitle: nil, desc: nil,
            start: Int(start.timeIntervalSince1970),
            end: Int(start.addingTimeInterval(minutes * 60).timeIntervalSince1970),
            genres: nil, channelId: channelId
        )
    }
}

extension Recording {
    static func fixture(
        id: Int = 1, name: String = "Show", start: Date, minutes: Double = 60, status: String = "pending",
        channelId: Int? = nil, epgEventId: Int? = nil
    ) -> Recording {
        Recording(
            id: id, name: name, startTime: Int(start.timeIntervalSince1970), duration: Int(minutes * 60),
            channelId: channelId, status: status, recurring: 0, epgEventId: epgEventId
        )
    }
}

extension Date {
    /// A time on a fixed day, away from any daylight saving change.
    static func at(_ hour: Int, _ minute: Int = 0, day: Int = 15) -> Date {
        Calendar.current.date(from: DateComponents(year: 2025, month: 1, day: day, hour: hour, minute: minute))!
    }
}

/// Polls until `condition` holds. The long timeout is for the whole suite
/// running in parallel, which can keep the main actor busy for seconds.
@MainActor
func waitUntil(timeout: Duration = .seconds(60), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
}
