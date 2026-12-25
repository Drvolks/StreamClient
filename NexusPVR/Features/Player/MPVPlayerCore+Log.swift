//
//  MPVPlayerCore+Log.swift
//  nextpvr-apple-client
//
//  The player's session in the Event Log
//

import Foundation
import Libmpv

nonisolated extension MPVPlayerCore {
    /// Opens this player's Event Log session on the first URL it plays, with
    /// the device and the player settings that matter when a stream fails.
    func startPlaybackSessionIfNeeded(url: URL) {
        guard playbackSessionId == nil else { return }
        playbackSessionId = UUID()
        log(.start(title: LogRedactor.pathAndQuery(of: url), host: NetworkEvent.hostLabel(for: url)))
        recordPlayback(.event, "Device: \(DiagnosticsInfo.deviceModel), \(DiagnosticsInfo.osVersion), app \(DiagnosticsInfo.appVersion)")
        recordPlayback(.event, "Player: \(playerSettingsSummary())")
    }

    private func log(_ kind: PlaybackSessionUpdateKind) {
        guard let playbackSessionId else { return }
        networkEventLogger.logPlayback(PlaybackSessionUpdate(sessionId: playbackSessionId, kind: kind))
    }

    /// Adds a line to this player's session. Text is redacted first.
    func recordPlayback(_ level: PlaybackLogLevel, _ text: String) {
        log(.line(level, LogRedactor.redact(text)))
    }

    /// Lets the views around the player note what they did to it (why it
    /// was closed, app lifecycle, audio session changes), so a session log
    /// says whether the app or mpv ended playback.
    func recordAppEvent(_ text: String) {
        recordPlayback(.event, text)
    }

    func endPlaybackSession(_ outcome: PlaybackSessionOutcome) {
        log(.end(outcome))
    }

    /// mpv lines worth keeping. "Set property:" echoes every option the app
    /// sets, including `http-header-fields` with the Authorization header.
    static func belongsInPlaybackLog(_ text: String) -> Bool {
        !text.isEmpty
            && !text.hasPrefix("Set property:")
            && !text.localizedCaseInsensitiveContains("http-header-fields")
            && !text.localizedCaseInsensitiveContains("authorization:")
    }

    /// Whether a line goes to the console: not when it repeats the last one.
    func shouldPrint(_ text: String, level: String) -> Bool {
        guard !text.isEmpty, !text.hasPrefix("Set property:") else { return false }
        let now = Date()
        let line = "\(level):\(text)"
        if lastPrintedMPVLog == line, now.timeIntervalSince(lastPrintedMPVLogAt) < 1 { return false }
        lastPrintedMPVLog = line
        lastPrintedMPVLogAt = now
        return true
    }

    static func endFileReasonName(_ reason: mpv_end_file_reason) -> String {
        switch reason {
        case MPV_END_FILE_REASON_EOF: "end of file"
        case MPV_END_FILE_REASON_STOP: "stopped"
        case MPV_END_FILE_REASON_QUIT: "quit"
        case MPV_END_FILE_REASON_ERROR: "error"
        case MPV_END_FILE_REASON_REDIRECT: "redirect"
        default: "reason \(reason.rawValue)"
        }
    }

    func logVideoInfo(_ info: MPVVideoInfo?) {
        guard !hasLoggedVideoInfo, let info, info.codec != nil else { return }
        hasLoggedVideoInfo = true
        recordPlayback(.event, "Video: \(info.summary)")
    }

    /// Writes which audio output opened, and with what layout, to the event
    /// log whenever it changes (#209), so a silent fallback from avfoundation
    /// to audiounit shows up when testing on a device.
    func logAudioOutputIfChanged() {
        guard let output = string("current-ao") else { return }
        let description = string("audio-out-params/hr-channels").map { "\(output) (\($0))" } ?? output
        guard description != lastAudioOutput else { return }
        lastAudioOutput = description
        recordPlayback(.event, "Audio output: \(description)")
    }

    // MARK: - Summaries

    private func playerSettingsSummary() -> String {
        var parts = ["vo", "hwdec", "ao", "audio-channels", "deinterlace", "cache-secs"].map { name in
            "\(name)=\(string(name) ?? "?")"
        }
        if options.isRecordingInProgress { parts.append("recording in progress") }
        if options.preferKeyframeSeek { parts.append("catch-up") }
        return parts.joined(separator: ", ")
    }

    /// Container, duration and seekability once mpv has opened the stream.
    func streamSummary() -> String {
        [
            string("file-format"),
            positive("duration").map { "duration \(Int($0))s" } ?? "no duration",
            string("seekable").map { "seekable=\($0)" },
            string("track-list/count").map { "\($0) track(s)" }
        ].compactMap(\.self).joined(separator: ", ")
    }

    /// Size, pixel format and decoder of the video mpv now outputs.
    func videoOutputSummary() -> String? {
        guard let width = string("video-params/w"), let height = string("video-params/h") else { return nil }
        return [
            "\(width)x\(height)",
            string("video-params/pixelformat"),
            string("video-params/gamma"),
            positive("container-fps").map { String(format: "%.3g fps", $0) },
            "hwdec=\(string("hwdec-current") ?? "no")"
        ].compactMap(\.self).joined(separator: ", ")
    }
}
