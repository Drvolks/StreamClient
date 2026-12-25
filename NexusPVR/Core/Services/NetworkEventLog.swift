//
//  NetworkEventLog.swift
//  DispatcherPVR
//
//  Observable event log for HTTP requests to the Dispatcharr backend
//

import Foundation
import Combine

/// Concrete observable implementation for network event logging.
@MainActor
final class NetworkEventLog: ObservableObject, NetworkEventLogging {
    @Published private(set) var events: [NetworkEvent] = []
    /// Playback sessions by id, one per `sessionId` row in `events`. Not
    /// published: mpv can log several lines a second, and the Event Log
    /// reads a snapshot when it opens rather than following every line.
    private(set) var sessions: [UUID: PlaybackSession] = [:]
    private let maxEvents = 200
    /// Lines kept across all playback sessions. Each session holds at most
    /// `PlaybackSession.maxLineCount`; past this total the oldest sessions
    /// lose their logs (their rows, counts and outcome stay).
    static let maxPlaybackLines = 5_000
    private(set) var playbackLineCount = 0

    nonisolated init() {}

    nonisolated func log(_ event: NetworkEvent) {
        Task { @MainActor in
            self.append(event)
            #if DEBUG
            if Self.printsToConsole(event) {
                print(Self.consoleLine(for: event))
            }
            #endif
        }
    }

    /// Playback updates come from mpv's event thread; the main queue keeps
    /// them in order, so a session never receives a line before its start.
    nonisolated func logPlayback(_ update: PlaybackSessionUpdate) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.apply(update)
            }
        }
    }

    func apply(_ update: PlaybackSessionUpdate) {
        let id = update.sessionId
        switch update.kind {
        case .start(let title, let host):
            guard sessions[id] == nil else { return }
            sessions[id] = PlaybackSession(id: id, startedAt: update.timestamp, title: title, host: host)
            append(NetworkEvent(
                timestamp: update.timestamp,
                method: "PLAY",
                path: title,
                statusCode: nil,
                isSuccess: true,
                durationMs: 0,
                responseSize: 0,
                errorDetail: nil,
                host: host,
                sessionId: id
            ))
        case .line(let level, let text):
            guard let before = sessions[id]?.lines.count else { return }
            sessions[id]?.append(PlaybackLogLine(timestamp: update.timestamp, level: level, text: text))
            playbackLineCount += (sessions[id]?.lines.count ?? before) - before
            enforcePlaybackLineBudget(sparing: id)
            #if DEBUG
            if level.isProblem { print("PLAYBACK [\(level.tag)] \(text)") }
            #endif
        case .end(let outcome):
            sessions[id]?.finish(outcome, at: update.timestamp)
        }
    }

    /// Empties the oldest sessions' logs until the total is back under
    /// `maxPlaybackLines`. The session being written is trimmed last, and
    /// then only past its first lines.
    private func enforcePlaybackLineBudget(sparing current: UUID) {
        guard playbackLineCount > Self.maxPlaybackLines else { return }
        let oldestFirst = events.compactMap(\.sessionId).filter { $0 != current }
        for id in oldestFirst where playbackLineCount > Self.maxPlaybackLines {
            playbackLineCount -= sessions[id]?.discardLines() ?? 0
        }
        if playbackLineCount > Self.maxPlaybackLines, let lines = sessions[current]?.lines.count {
            let keep = max(0, lines - (playbackLineCount - Self.maxPlaybackLines))
            playbackLineCount -= sessions[current]?.discardLines(keeping: keep) ?? 0
        }
    }

    private func append(_ event: NetworkEvent) {
        events.append(event)
        if events.count > maxEvents {
            let dropped = events.prefix(events.count - maxEvents)
            events.removeFirst(events.count - maxEvents)
            for id in dropped.compactMap(\.sessionId) {
                playbackLineCount -= sessions[id]?.lines.count ?? 0
                sessions[id] = nil
            }
        }
    }

    func clear() {
        events.removeAll()
        sessions.removeAll()
        playbackLineCount = 0
    }

    /// Only failures go to the console (debug builds). Requests that
    /// succeed, and the "request started" notes, would drown them out; the
    /// in-app Event Log still keeps every event.
    nonisolated static func printsToConsole(_ event: NetworkEvent) -> Bool {
        !event.isSuccess
    }

    nonisolated private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    nonisolated static func consoleLine(for event: NetworkEvent) -> String {
        let time = timeFormatter.string(from: event.timestamp)
        let status = event.statusCode.map { " → \($0)" } ?? (event.isSuccess ? "" : " → ERR")
        let duration = event.durationMs > 0 ? " (\(event.durationMs)ms)" : ""
        let host = event.host.map { " [\($0)]" } ?? ""
        var line = "\(time) \(event.method)\(host) \(event.path)\(status)\(duration)"
        if let detail = event.errorDetail {
            line += "\n  \(detail)"
        }
        return line
    }
}
