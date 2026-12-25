//
//  MPVPlayerCore+Events.swift
//  nextpvr-apple-client
//
//  What mpv reports while it plays
//

import Foundation
import Libmpv
import SwiftUI
import os

nonisolated extension MPVPlayerCore {
    func startEventLoop() {
        eventLoopGroup.enter()
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            defer { self?.eventLoopGroup.leave() }
            while let self, !isDestroyed, let mpv {
                guard let event = mpv_wait_event(mpv, 0.5) else { continue }
                if isDestroyed { break }
                handleEvent(event.pointee)
                if event.pointee.event_id == MPV_EVENT_SHUTDOWN { break }
            }
            print("MPV: Event loop ended")
        }
    }

    private func handleEvent(_ event: mpv_event) {
        switch event.event_id {
        case MPV_EVENT_LOG_MESSAGE:
            if let message = event.data?.assumingMemoryBound(to: mpv_event_log_message.self).pointee {
                handleLog(message)
            }

        case MPV_EVENT_START_FILE:
            recordPlayback(.event, "Opening stream")
            streamHealth.withLock { $0.streamOpened() }

        case MPV_EVENT_SEEK:
            streamHealth.withLock { $0.seekStarted() }

        case MPV_EVENT_FILE_LOADED:
            recordPlayback(.event, "Stream opened: \(streamSummary())")
            avoidAccessibilityAudioTrackIfNeeded()

        case MPV_EVENT_PLAYBACK_RESTART:
            recordPlayback(.event, "Playback started")
            streamHealth.withLock { $0.playbackStarted() }
            let info = getVideoInfo()
            Self.scheduleOnMain { [weak self] in
                self?.callbacks.onVideoInfoUpdate?(info)
                self?.callbacks.onPlaybackRestarted?()
                self?.logVideoInfo(info)
            }

        case MPV_EVENT_AUDIO_RECONFIG:
            logAudioOutputIfChanged()

        case MPV_EVENT_VIDEO_RECONFIG:
            if let params = videoOutputSummary() {
                recordPlayback(.event, "Video output: \(params)")
            }

        case MPV_EVENT_END_FILE:
            if let end = event.data?.assumingMemoryBound(to: mpv_event_end_file.self).pointee {
                handleEndOfFile(end)
            }

        case MPV_EVENT_PROPERTY_CHANGE:
            if let property = event.data?.assumingMemoryBound(to: mpv_event_property.self).pointee,
               property.format == MPV_FORMAT_FLAG,
               let flag = property.data?.assumingMemoryBound(to: Int32.self).pointee {
                handleChange(of: String(cString: property.name), to: flag != 0)
            }

        default:
            break
        }
    }

    private func handleLog(_ message: mpv_event_log_message) {
        guard let cText = message.text else { return }
        let text = String(cString: cText).trimmingCharacters(in: .whitespacesAndNewlines)
        let level = message.level.map { String(cString: $0) } ?? "info"
        let prefix = message.prefix.map { String(cString: $0) } ?? "mpv"
        let isError = level == "error"
        streamHealth.withLock { $0.logged(level: level, prefix: prefix, text: text) }
        // mpv errors reach the Event Log through the playback session (a
        // session with errors counts as a problem).
        if Self.belongsInPlaybackLog(text) {
            recordPlayback(PlaybackLogLevel(mpvLevel: level), "[\(prefix)] \(text)")
        }
        // Temporary (#119): mpv_request_log_messages is bumped to "v" for
        // catch-up — print everything there (cache/demuxer/stream-open
        // progress) so the next device capture shows which internal step the
        // ~25s stall is actually stuck in.
        if isError || level == "fatal" || options.preferKeyframeSeek, shouldPrint(text, level: level) {
            print("MPV [\(level)]: \(text)")
        }

        if !isChangingTrack {
            // Capture HTTP errors for on-screen display. Prefer HTTP errors (e.g.
            // "503 Service Unavailable") over generic "Failed to open" messages
            // that follow.
            if level == "warn" && text.contains("HTTP error") {
                lastPlaybackError = text
            } else if isError, lastPlaybackError == nil,
                      text.contains("Failed to open") || text.contains("Failed to recognize") {
                lastPlaybackError = text
            }
            if isError, tryNextVariantAfterSegmentError(text) { return }
        }

        #if !os(macOS)
        if isError { fallBackFromHardwareDecoding(text) }
        #endif
    }

    #if !os(macOS)
    private func fallBackFromHardwareDecoding(_ error: String) {
        // Detect hardware decoding surface failures on iOS/tvOS for
        // VideoToolbox formats the device can't hand over
        // (e.g. p010 for 10-bit HDR, or some 4K HEVC streams).
        // Fall back to videotoolbox-copy which copies frames to CPU memory.
        if !hasTriedHwdecCopy, ["texture", "hardware decod", "surface failed"].contains(where: error.contains) {
            hasTriedHwdecCopy = true
            set("hwdec", "videotoolbox-copy")
            hasLoggedVideoInfo = false  // Re-log video info after hwdec change
            recordPlayback(.warn, "Hardware decoding fallback → videotoolbox-copy")
        }

        // Some live HLS feeds repeatedly fail VT init (err=-12906) before
        // eventually falling back to software. Disable hwdec early for this
        // session to reduce startup stalls and repeated decoder churn.
        if !hasDisabledHwdecForSession, error.contains("Failed setup for format videotoolbox_vld") {
            hasDisabledHwdecForSession = true
            set("hwdec", "no")
            recordPlayback(.warn, "Hardware decoding disabled after VideoToolbox setup failures")
        }
    }
    #endif

    private func handleEndOfFile(_ end: mpv_event_end_file) {
        let isError = end.reason == MPV_END_FILE_REASON_ERROR
        let error = isError ? String(cString: mpv_error_string(end.error)) : ""
        recordPlayback(
            isError ? .error : .event,
            "Stream ended (\(Self.endFileReasonName(end.reason)))\(isError ? ": \(error)" : "")"
        )
        if end.reason == MPV_END_FILE_REASON_EOF {
            playbackReachedEnd()
        } else if isError {
            // Ignore transient errors during audio/subtitle track changes —
            // mpv may internally seek to resync, which fails on non-seekable streams.
            if isChangingTrack || tryMasterPlaylistFallbackIfNeeded() { return }
            if shouldRecoverLiveHLS(after: error) { return recoverLiveHLS() }

            let detail = lastPlaybackError ?? error
            lastPlaybackError = nil
            endPlaybackSession(.failed(LogRedactor.redact(detail)))
            Self.scheduleOnMain { [weak self] in
                self?.errorBinding?.wrappedValue = detail
            }
        }
    }

    private func handleChange(of property: String, to value: Bool) {
        switch property {
        case "paused-for-cache" where value != lastPausedForCache:
            lastPausedForCache = value
            if value { streamHealth.withLock { $0.bufferingStarted() } }
            recordPlayback(.event, value ? "Buffering (cache empty)" : "Buffering finished")
        case "eof-reached" where value && !isChangingTrack:
            if playbackReachedEnd() { recordPlayback(.event, "End of stream reached") }
        default:
            break
        }
    }

    /// Returns false when a live HLS stream only stopped for a moment and is
    /// being opened again.
    @discardableResult
    private func playbackReachedEnd() -> Bool {
        if isLiveHLS, flag("seekable") == false {
            recoverLiveHLS()
            return false
        }
        Self.scheduleOnMain { [weak self] in
            self?.callbacks.onPlaybackEnded?()
        }
        return true
    }
}
