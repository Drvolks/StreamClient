//
//  DemoDataProvider+Recordings.swift
//  PVR Client
//
//  The demo recordings, and what the user schedules or cancels until the app quits
//

import Foundation

extension DemoDataProvider {
    private static var scheduledEventIds = Set<Int>()
    private static var cancelledRecordingIds = Set<Int>()
    private static var series = [
        RecurringRecording(id: 8001, name: "The Quantum Detective", channelID: 1009, channel: "Sci-Fi Universe", enabled: true),
        RecurringRecording(id: 8002, name: "Stand-Up Spotlight", channelID: 1005, channel: "Comedy Gold", enabled: true)
    ]
    private static var lastSeriesId = 8100

    /// Added to an event id to name its recording.
    private static let singleRecordingOffset = 100_000
    private static let seriesRecordingOffset = 200_000

    // MARK: - Actions

    static func scheduleRecording(eventId: Int) {
        scheduledEventIds.insert(eventId)
    }

    static func scheduleSeriesRecording(eventId: Int) {
        scheduleRecording(eventId: eventId)
        guard let program = channels.flatMap({ listings(for: $0.id) }).first(where: { $0.id == eventId }) else { return }
        let name = seriesName(of: program)
        guard !series.contains(where: { $0.name == name }) else { return }
        lastSeriesId += 1
        series.append(RecurringRecording(id: lastSeriesId, name: name, channelID: nil, channel: nil, enabled: true))
    }

    static func cancelRecording(recordingId: Int) {
        if scheduledEventIds.remove(recordingId - singleRecordingOffset) == nil {
            cancelledRecordingIds.insert(recordingId)
        }
    }

    static func cancelSeriesRecording(recurringId: Int) {
        series.removeAll { $0.id == recurringId }
    }

    // MARK: - Lists

    static func recurringRecordings() -> [RecurringRecording] {
        series
    }

    static func recordings() -> (completed: [Recording], recording: [Recording], scheduled: [Recording]) {
        let now = Date()
        let programs = channels.flatMap { listings(for: $0.id) }

        // The first airing of each episode to come.
        let episodes = series.flatMap { series in
            var seen = Set<String>()
            return programs.filter { program in
                guard program.startDate > now, !scheduledEventIds.contains(program.id),
                      series.channelID == nil || series.channelID == program.channelId,
                      let info = program.seriesInfo, seriesName(of: program) == series.name else { return false }
                return seen.insert(info.shortDisplayString).inserted
            }.map { recording(of: $0, id: $0.id + seriesRecordingOffset, series: series.id) }
        }
        let singles = programs.filter { scheduledEventIds.contains($0.id) }
            .map { recording(of: $0, id: $0.id + singleRecordingOffset) }

        var completed = completedRecordings(now).filter { !cancelledRecordingIds.contains($0.id) }
        var scheduled = (scheduledRecordings(now) + episodes).filter { !cancelledRecordingIds.contains($0.id) } + singles

        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing-empty-completed-recordings") { completed = [] }
        if arguments.contains("--ui-testing-empty-scheduled-recordings") { scheduled = [] }
        if arguments.contains("--ui-testing-empty-series-recordings") {
            completed.removeAll { $0.seriesInfo != nil }
            scheduled.removeAll { $0.seriesInfo != nil }
        }
        return (completed: completed, recording: [], scheduled: scheduled)
    }

    private static func seriesName(of program: Program) -> String {
        program.seriesInfo?.seriesName ?? program.name
    }

    // MARK: - Recordings

    private static func completedRecordings(_ now: Date) -> [Recording] {
        [
            recording(
                id: 9001, "Extreme Ironing Championship", "Season 4 Finale",
                "The world's most intense ironing competition reaches its thrilling conclusion.",
                start: now.addingTimeInterval(-2 * 3600), minutes: 90, channelId: 1001, genres: ["Sports"],
                file: "ironing.ts", size: 3_200_000_000, position: 1800
            ),
            recording(
                id: 9002, "Evening News with Anderson Scooper", nil,
                "In-depth reporting on the stories that matter most.",
                start: now.addingTimeInterval(-4 * 3600), minutes: 60, channelId: 1002, genres: ["News"],
                file: "news.ts", size: 2_100_000_000
            ),
            recording(
                id: 9003, "Documentary: How Cat Videos Conquered the Internet", nil,
                "The surprisingly complex story of feline internet fame.",
                start: now.addingTimeInterval(-24 * 3600), minutes: 90, channelId: 1006, genres: ["Documentary", "Technology"],
                file: "catvids.ts", size: 4_500_000_000
            ),
            recording(
                id: 9006, "The Quantum Detective", "S03E08 - The Parallel Alibi",
                "Detective Marsh investigates a murder where the suspect was provably in two cities at the same time.",
                start: now.addingTimeInterval(-3 * 3600), minutes: 60, channelId: 1009, genres: ["Sci-Fi", "Mystery"],
                file: "quantum_detective_s03e08.ts", size: 1_800_000_000, series: 8001
            )
        ]
    }

    private static func scheduledRecordings(_ now: Date) -> [Recording] {
        [
            recording(
                id: 9004, "Hockey: Poutine Pucks vs Maple Laughs", nil, "Original Six rivalry night at the Beluga Centre.",
                start: now.addingTimeInterval(3600), minutes: 180, channelId: 1003, genres: ["Sports", "Hockey"]
            ),
            recording(
                id: 9005, "Football: Artisanal FC vs Cheddar United", nil, "London derby at the Sourdough Stadium.",
                start: now.addingTimeInterval(2 * 3600), minutes: 120, channelId: 1007, genres: ["Sports", "Soccer"]
            )
        ]
    }

    private static func recording(of program: Program, id: Int, series: Int? = nil) -> Recording {
        recording(
            id: id, program.name, program.subtitle, program.desc,
            start: program.startDate, minutes: program.durationMinutes, channelId: program.channelId,
            genres: program.genres, series: series, eventId: program.id
        )
    }

    /// Completed when it has a `file`, scheduled otherwise.
    private static func recording(
        id: Int, _ name: String, _ subtitle: String?, _ desc: String?,
        start: Date, minutes: Int, channelId: Int?, genres: [String]?,
        file: String? = nil, size: Int64? = nil, position: Int? = nil, series: Int? = nil, eventId: Int? = nil
    ) -> Recording {
        Recording(
            id: id, name: name, subtitle: subtitle, desc: desc,
            startTime: Int(start.timeIntervalSince1970), duration: minutes * 60,
            channel: channels.first { $0.id == channelId }?.name, channelId: channelId,
            status: file == nil ? "pending" : "ready", file: file.map { "/recordings/\($0)" },
            recurring: series == nil ? 0 : 1, recurringParent: series, epgEventId: eventId,
            size: size, quality: file == nil ? nil : "HD", genres: genres, playbackPosition: position
        )
    }
}
