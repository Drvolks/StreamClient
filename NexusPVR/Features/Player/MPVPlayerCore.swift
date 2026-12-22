//
//  MPVPlayerCore.swift
//  nextpvr-apple-client
//
//  Core MPV player implementation — extracted from PlayerView.swift
//

import Foundation
import SwiftUI
import Libmpv
import QuartzCore
import os
#if os(macOS)
import AppKit
import IOKit.pwr_mgt
#else
import UIKit
#endif

nonisolated class MPVPlayerCore: NSObject, @unchecked Sendable {
    /// Helper to schedule work safely onto the main dispatch queue from any thread (including mpv render callbacks).
    /// Uses DispatchQueue.main.async to satisfy queue-assertion APIs that crash on non-main-queue invocation.
    internal nonisolated static func scheduleOnMain(_ closure: @MainActor @escaping () -> Void) {
        DispatchQueue.main.async {
            closure()
        }
    }

    private var mpv: OpaquePointer?
    /// Where playback errors are shown. Changes with the player view when one
    /// takes a running player over; main thread only.
    var errorBinding: Binding<String?>?
    private var isDestroyed = false
    private var positionTimer: Timer?
    private let eventLoopGroup = DispatchGroup()
    /// Dedicated serial queue for every mpv call catch-up (#119) issues off
    /// the main thread: position polling (`startPositionPolling()`) and the
    /// seek command itself (`seek(seconds:)`/`seekTo(position:)`). A
    /// slow/blocked mpv core during a catch-up seek — reopening the demuxer
    /// against a slow/remote proxy — blocks whichever thread calls into mpv
    /// while it's busy; both of these calls used to run on the main thread,
    /// which is why an unrelated HTTP status-poll timer was observed
    /// freezing in lockstep on-device (the whole main thread was blocked,
    /// not just mpv). One shared serial queue keeps catch-up's own mpv
    /// calls from racing each other while none of them can block the main
    /// thread anymore. Live/recording paths are untouched — still the
    /// synchronous main-thread calls as always.
    private let catchupPollQueue = DispatchQueue(label: "MPVPlayerCore.catchupPoll")
    /// Caps how many catch-up polls can be queued during a stall (~2s of
    /// backlog at the 0.5s tick rate) so a very long stall doesn't pile up
    /// unboundedly. Read/written from both the main thread (Timer tick) and
    /// `catchupPollQueue` (completion) — an informal race like the rest of
    /// this `@unchecked Sendable` class's polling state; worst case is an
    /// off-by-one on the cap, never a crash.
    private var pendingCatchupPolls = 0
    var onPositionUpdate: ((Double, Double) -> Void)?
    var onPlaybackEnded: (() -> Void)?
    /// Fired specifically on MPV_EVENT_PLAYBACK_RESTART — unlike
    /// onVideoInfoUpdate (which also fires from routine position-poll
    /// ticks), this only fires when mpv actually resumes after a seek/
    /// buffering pause, so it's the reliable signal for e.g. clearing a
    /// "Seeking…" indicator (#119).
    var onPlaybackRestarted: (() -> Void)?
    var onVideoInfoUpdate: ((String?, Int?, String?, String?, Int64, String?, Double) -> Void)?
    let recordingMonitor = MPVRecordingMonitor()
    var isRecordingInProgress = false
    var recordingStartTime: Date?
    /// Raw, unindexed MPEG-TS proxied streams (Dispatcharr catch-up, #119)
    /// don't have a reliable keyframe index the way a properly-muxed
    /// recording does, so the app's default precise (`hr-seek`) seeking
    /// lands mid-GOP and forces the decoder to grind through corrupted
    /// frames until the next real keyframe — several seconds of
    /// "hardware accelerator failed to decode picture" spam. Forcing
    /// keyframe-only seeking for these streams trades a little seek
    /// precision for landing cleanly and immediately.
    var preferKeyframeSeek = false
    private var lastCodec: String?
    private var lastHeight: Int?
    private var lastHwdec: String?
    private var lastAudioChannels: String?
    private var hasTriedHwdecCopy = false
    private var currentURLPath: String?
    private var currentURL: URL?
    private var sourceURL: URL?
    private var streamHeaders: [String: String] = [:]
    private var lastPlaybackError: String?
    /// The audio output last written to the event log, e.g. "avfoundation
    /// (5.1)". Only touched on the event loop.
    private var lastAudioOutput: String?
    private var hasTriedMasterPlaylistFallback = false
    private var masterVariantCandidates: [URL] = []
    private var failedVariantURLs: Set<String> = []
    private var recoveryVariantCursor = 0
    private var lastLiveHLSReloadAt: Date = .distantPast
    private var hasDisabledHwdecForSession = false
    private var hasAppliedLiveHLSProfile = false
    private var lastPrintedMPVLog: String?
    private var lastPrintedMPVLogAt: Date = .distantPast
    private let networkEventLogger: any NetworkEventLogging
    /// The Event Log playback session for this player, started by the first
    /// `loadURL` and ended by `destroy()`. Written on the main thread before
    /// mpv is asked to open anything, read from the event loop afterwards.
    private var playbackSessionId: UUID?
    /// Last "paused-for-cache" value written to the session, to log changes only.
    private var lastPausedForCache = false

    /// Counted on the event loop, read by `videoStats()`.
    private let streamHealth = OSAllocatedUnfairLock(initialState: StreamHealth())
    /// Where `videoStats()` reads mpv. Never on the main thread: a reading can
    /// wait for mpv's core, and the display layer gets its frames there.
    private let videoStatsQueue = DispatchQueue(label: "MPVPlayerCore.videoStats", qos: .utility)

    // Performance stats accumulation
    private var fpsSamples: [Double] = []
    private var bitrateSamples: [Double] = []
    private var peakAvsync: Double = 0

    init(networkEventLogger: any NetworkEventLogging) {
        self.networkEventLogger = networkEventLogger
        super.init()
    }

    // Note: no deinit. Owners (ActivePlayerSession, PlayerView) are responsible
    // for calling `destroy()` explicitly before releasing the instance. Swift 6
    // makes deinit nonisolated, and `destroy()` touches main-actor state.

    func destroy() {
        guard !isDestroyed else { return }
        isDestroyed = true

        recordPlayback(.event, "Player closed by the app")
        endPlaybackSession(.ended("Closed"))

        // Let a reading in progress finish; later ones see `isDestroyed`.
        videoStatsQueue.sync {}

        savePlayerStats()
        stopPositionPolling()

        // Nil out callbacks to break reference cycles with SwiftUI @State
        onPositionUpdate = nil
        onPlaybackEnded = nil
        onPlaybackRestarted = nil
        onVideoInfoUpdate = nil
        recordingMonitor.stop()

        // Tell mpv to quit gracefully — this shuts down the VO thread, audio, etc.
        if let mpv = mpv {
            mpv_command_string(mpv, "quit")
        }

        // Wait for the event loop thread to finish (it exits on MPV_EVENT_SHUTDOWN)
        eventLoopGroup.wait()

        if let mpv = mpv {
            mpv_terminate_destroy(mpv)
            self.mpv = nil
        }
    }

    func startPositionPolling() {
        stopPositionPolling()
        var statsCounter = 0
        positionTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self else { return }

            if self.preferKeyframeSeek {
                guard self.pendingCatchupPolls < 4 else { return }
                self.pendingCatchupPolls += 1
                statsCounter += 1
                let tick = statsCounter
                self.catchupPollQueue.async {
                    defer { self.pendingCatchupPolls -= 1 }
                    let position = self.getTimePosition()
                    let duration = self.getDuration()

                    // Catch-up is never isRecordingInProgress, so the
                    // growing-duration/stall-recovery branch the main-thread
                    // path below has doesn't apply here — nothing skipped.
                    let shouldQueryInfo = tick % 4 == 0 || self.lastCodec == nil
                    var info: (codec: String?, width: Int?, height: Int?, hwdec: String?, audioChannels: String?, droppedFrames: Int64, gamma: String?, fps: Double)?
                    if shouldQueryInfo {
                        let i = self.getVideoInfo()
                        info = i
                        let changed = i.codec != self.lastCodec || i.height != self.lastHeight || i.hwdec != self.lastHwdec || i.audioChannels != self.lastAudioChannels
                        if changed {
                            self.lastCodec = i.codec
                            self.lastHeight = i.height
                            self.lastHwdec = i.hwdec
                            self.lastAudioChannels = i.audioChannels
                            if i.codec != nil {
                                self.logVideoInfo(i)
                            }
                        }
                    }

                    // Safe to call off-main: every onPositionUpdate/
                    // onVideoInfoUpdate consumer (MPVContainerView on all
                    // three platforms) already wraps its own state mutation
                    // in DispatchQueue.main.async.
                    self.onPositionUpdate?(position, duration)
                    if let info {
                        self.onVideoInfoUpdate?(info.codec, info.height, info.hwdec, info.audioChannels, info.droppedFrames, info.gamma, info.fps)
                    }
                }
                return
            }

            // Timers scheduled on the main RunLoop fire on the main thread —
            // safe to assume MainActor isolation here. Swift 6's Timer closure
            // is @Sendable, which is why we need this hop to access self's
            // MainActor-isolated members.
            MainActor.assumeIsolated {
                let position = self.getTimePosition()
                var duration = self.getDuration()

            // For recordings in progress: estimate growing duration via HLS playlist,
            // start time, or HEAD, then subtract a 15s safety margin so the seek bar
            // and playback never reach the actual write edge (same approach as Kodi's
            // NextPVR addon). The demuxer still has real data beyond this
            // point, preventing EOF stalls during normal playback.
            if self.isRecordingInProgress {
                self.recordingMonitor.updateBaseline(duration: duration)
                self.recordingMonitor.refreshIfNeeded()
                let estimated = self.recordingMonitor.estimatedDuration
                var knownEnd = max(duration, estimated)
                if let start = self.recordingStartTime {
                    let elapsed = max(0, Date().timeIntervalSince(start))
                    knownEnd = max(knownEnd, elapsed)
                }
                duration = max(0, knownEnd - 15)
                self.reportedDuration = duration
                self.checkRecordingStalled(position: position, knownEnd: knownEnd)
            }

            // Only query full video info every 2 seconds (4 ticks) to reduce mpv lock contention.
            // Position/duration are lightweight reads; getVideoInfo reads 6+ properties.
            statsCounter += 1
            let shouldQueryInfo = statsCounter % 4 == 0 || self.lastCodec == nil

            var info: (codec: String?, width: Int?, height: Int?, hwdec: String?, audioChannels: String?, droppedFrames: Int64, gamma: String?, fps: Double)?
            if shouldQueryInfo {
                let i = self.getVideoInfo()
                info = i
                let changed = i.codec != self.lastCodec || i.height != self.lastHeight || i.hwdec != self.lastHwdec || i.audioChannels != self.lastAudioChannels
                if changed {
                    self.lastCodec = i.codec
                    self.lastHeight = i.height
                    self.lastHwdec = i.hwdec
                    self.lastAudioChannels = i.audioChannels
                    if i.codec != nil {
                        self.logVideoInfo(i)
                    }
                }
            }

            // Log performance stats every 10 seconds (less frequent to reduce lock pressure)
            // Disabled by default — uncomment for diagnostics. Each call reads 7 mpv properties
            // which can cause frame drops on constrained hardware (4K HEVC on Apple TV).
            // if statsCounter % 20 == 0 {
            //     self.logPerformanceStats()
            // }

            self.onPositionUpdate?(position, duration)
                if let info {
                    self.onVideoInfoUpdate?(info.codec, info.height, info.hwdec, info.audioChannels, info.droppedFrames, info.gamma, info.fps)
                }
            }
        }
    }

    func stopPositionPolling() {
        positionTimer?.invalidate()
        positionTimer = nil
    }

    private func logPerformanceStats() {
        guard let mpv = mpv else { return }

        var droppedFrames: Int64 = 0
        mpv_get_property(mpv, "frame-drop-count", MPV_FORMAT_INT64, &droppedFrames)

        var decoderDroppedFrames: Int64 = 0
        mpv_get_property(mpv, "decoder-frame-drop-count", MPV_FORMAT_INT64, &decoderDroppedFrames)

        var fps: Double = 0
        mpv_get_property(mpv, "estimated-vf-fps", MPV_FORMAT_DOUBLE, &fps)

        var avsync: Double = 0
        mpv_get_property(mpv, "avsync", MPV_FORMAT_DOUBLE, &avsync)

        var voDelayed: Int64 = 0
        mpv_get_property(mpv, "vo-delayed-frame-count", MPV_FORMAT_INT64, &voDelayed)

        var videoBitrate: Double = 0
        mpv_get_property(mpv, "video-bitrate", MPV_FORMAT_DOUBLE, &videoBitrate)

        var cacheUsed: Int64 = 0
        mpv_get_property(mpv, "demuxer-cache-duration", MPV_FORMAT_INT64, &cacheUsed)

        // Accumulate samples for averages
        if fps > 0 { fpsSamples.append(fps) }
        if videoBitrate > 0 { bitrateSamples.append(videoBitrate / 1000) }
        peakAvsync = max(peakAvsync, abs(avsync))

        print("MPV [perf]: fps=\(String(format: "%.1f", fps)) avsync=\(String(format: "%.3f", avsync))s dropped=\(droppedFrames) decoder-dropped=\(decoderDroppedFrames) vo-delayed=\(voDelayed) bitrate=\(String(format: "%.0f", videoBitrate / 1000))kbps cache=\(cacheUsed)s")
    }

    func savePlayerStats() {
        guard let mpv = mpv else { return }

        var droppedFrames: Int64 = 0
        mpv_get_property(mpv, "frame-drop-count", MPV_FORMAT_INT64, &droppedFrames)

        var decoderDroppedFrames: Int64 = 0
        mpv_get_property(mpv, "decoder-frame-drop-count", MPV_FORMAT_INT64, &decoderDroppedFrames)

        var voDelayed: Int64 = 0
        mpv_get_property(mpv, "vo-delayed-frame-count", MPV_FORMAT_INT64, &voDelayed)

        let avgFps = fpsSamples.isEmpty ? 0 : fpsSamples.reduce(0, +) / Double(fpsSamples.count)
        let avgBitrate = bitrateSamples.isEmpty ? 0 : bitrateSamples.reduce(0, +) / Double(bitrateSamples.count)

        var stats = PlayerStats()
        stats.avgFps = avgFps
        stats.avgBitrateKbps = avgBitrate
        stats.totalDroppedFrames = droppedFrames
        stats.totalDecoderDroppedFrames = decoderDroppedFrames
        stats.totalVoDelayedFrames = voDelayed
        stats.maxAvsync = peakAvsync
        stats.save()
    }

    func getTimePosition() -> Double {
        guard let mpv = mpv else { return 0 }
        var position: Double = 0
        mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &position)
        return position
    }

    func getDuration() -> Double {
        guard let mpv = mpv else { return 0 }
        var duration: Double = 0
        mpv_get_property(mpv, "duration", MPV_FORMAT_DOUBLE, &duration)
        return duration
    }

    /// The last duration reported to the UI (with 15s margin already applied).
    /// Set by PlayerView via the position timer callback.
    var reportedDuration: Double = 0

    /// The duration as the position timer reports it to the player view.
    var shownDuration: Double {
        isRecordingInProgress ? reportedDuration : getDuration()
    }

    func seek(seconds: Int) {
        // Catch-up (#119): mpv_command_string("seek ...") is called directly
        // on the main thread from the UI's seek button/drag handler. If
        // mpv's core blocks reopening the demuxer against a slow/remote
        // proxy, that call blocks too — freezing the whole app, not just
        // playback (confirmed on-device: this, not the position-polling
        // timer already fixed, is what an unrelated HTTP status-poll timer
        // going silent in lockstep was actually catching). Nothing here
        // needs the result synchronously, so route it off-main. Re-checks
        // self.mpv fresh inside the block rather than capturing today's
        // value, in case teardown races a still-pending seek.
        if preferKeyframeSeek {
            catchupPollQueue.async { [weak self] in
                guard let self, let mpv = self.mpv else { return }
                let command = "seek \(seconds) relative+keyframes"
                print("MPV: issuing '\(command)' (preferKeyframeSeek=true)")
                let result = mpv_command_string(mpv, command)
                if result < 0 {
                    print("MPV: seek command failed: \(result)")
                }
            }
            return
        }

        guard let mpv = mpv else { return }
        var actualSeconds = seconds
        if isRecordingInProgress {
            // Use the smaller of mpv's available duration and the UI-reported
            // duration (which already has the 15s safety margin applied) for raw TS streams.
            // For HLS, all segments from the start are retained (-hls_list_size 0) and
            // force-seekable is enabled, so seeking across the entire recorded duration
            // (reportedDuration) is valid without being constrained by mpv's readahead cache.
            let ext = currentURL?.pathExtension.lowercased()
            let isHLS = ext == "m3u8"
            let mpvDuration = getDuration()
            let safeDuration: Double
            if isHLS {
                safeDuration = reportedDuration
            } else if mpvDuration > 0 && reportedDuration > 0 {
                safeDuration = min(mpvDuration, reportedDuration)
            } else {
                safeDuration = max(mpvDuration, reportedDuration)
            }
            if safeDuration > 0 {
                let position = getTimePosition()
                if seconds > 0 {
                    let maxSeek = Int(safeDuration - position)
                    if maxSeek <= 0 { return }
                    actualSeconds = min(seconds, maxSeek)
                } else if seconds < 0 {
                    let minSeek = Int(-position)
                    actualSeconds = max(seconds, minSeek)
                }
            }
        }
        let command = "seek \(actualSeconds) relative"
        print("MPV: issuing '\(command)' (preferKeyframeSeek=false)")
        let result = mpv_command_string(mpv, command)
        if result < 0 {
            print("MPV: seek command failed: \(result)")
        }
    }

    func seekTo(position: Double) {
        // See seek(seconds:) — same off-main rationale for catch-up (#119).
        if preferKeyframeSeek {
            catchupPollQueue.async { [weak self] in
                guard let self, let mpv = self.mpv else { return }
                let command = "seek \(position) absolute+keyframes"
                print("MPV: issuing '\(command)' (preferKeyframeSeek=true)")
                let result = mpv_command_string(mpv, command)
                if result < 0 {
                    print("MPV: seekTo command failed: \(result)")
                }
            }
            return
        }

        guard let mpv = mpv else { return }
        var target = position
        // Clamp seeks: for HLS, clamp to reportedDuration (the recorded content so far);
        // for TS growing-file streams, clamp to the smaller of mpvDuration and reportedDuration.
        if isRecordingInProgress {
            let ext = currentURL?.pathExtension.lowercased()
            let isHLS = ext == "m3u8"
            let mpvDuration = getDuration()
            let safeDuration: Double
            if isHLS {
                safeDuration = reportedDuration
            } else if mpvDuration > 0 && reportedDuration > 0 {
                safeDuration = min(mpvDuration, reportedDuration)
            } else {
                safeDuration = max(mpvDuration, reportedDuration)
            }
            if safeDuration > 0 {
                target = min(target, safeDuration)
            }
        }
        let command = "seek \(target) absolute"
        print("MPV: issuing '\(command)' (preferKeyframeSeek=false)")
        let result = mpv_command_string(mpv, command)
        if result < 0 {
            print("MPV: seekTo command failed: \(result)")
        }
    }

    func startRecordingMonitor(url: URL) {
        guard let mpv = mpv else { return }
        recordingMonitor.start(mpv: mpv, url: url.absoluteString, startTime: recordingStartTime, headers: streamHeaders)
    }

    // MARK: - Stalled in-progress recording recovery (#127)

    private var lastAdvancingPosition: Double = 0
    private var positionStalledSince: Date = .distantPast
    private var lastStallReloadAt: Date = .distantPast
    private var lastStallReloadTarget: Double?

    /// Detects playback parked at the write edge of a growing recording — which
    /// the demuxer's EOF retry loop will never resolve on its own — and reopens
    /// the stream far enough behind the edge to have decodable content.
    /// See `StalledRecordingRecovery` for the rules.
    private func checkRecordingStalled(position: Double, knownEnd: Double) {
        if position > lastAdvancingPosition + 0.5 {
            lastAdvancingPosition = position
            positionStalledSince = Date()
            return
        }
        // A user pause is not a stall. (mpv's `pause` is the user's; rebuffering
        // shows up as paused-for-cache, which is exactly what we want to catch.)
        guard !isPaused else {
            positionStalledSince = Date()
            return
        }
        // First tick after a load: start the clock rather than counting the gap
        // since .distantPast as an eternity-long stall.
        guard positionStalledSince > .distantPast else {
            positionStalledSince = Date()
            return
        }

        let now = Date()
        guard StalledRecordingRecovery.shouldReload(
            position: position,
            knownEnd: knownEnd,
            stalledFor: now.timeIntervalSince(positionStalledSince),
            sinceLastReload: now.timeIntervalSince(lastStallReloadAt),
            lastReloadTarget: lastStallReloadTarget
        ) else { return }

        let target = StalledRecordingRecovery.reloadTarget(position: position, knownEnd: knownEnd)
        lastStallReloadAt = now
        lastStallReloadTarget = target
        reloadRecording(at: target, position: position, knownEnd: knownEnd)
    }

    private func reloadRecording(at target: Double, position: Double, knownEnd: Double) {
        guard let mpv, let url = recordingMonitor.currentURL else { return }

        let command = "loadfile \"\(url)\" replace -1 start=\(String(format: "%.1f", target))"
        let result = mpv_command_string(mpv, command)
        if result < 0 {
            print("MPV: stalled-recording reload failed: \(String(cString: mpv_error_string(result)))")
            return
        }
        print("MPV: recording stalled at \(String(format: "%.1f", position))s "
            + "(edge \(String(format: "%.1f", knownEnd))s) — reopening at \(String(format: "%.1f", target))s")
        // The reopened file re-probes its duration, so the size/duration anchor
        // the estimate extrapolates from has to be taken again.
        recordingMonitor.resetBaseline()
        positionStalledSince = .distantPast
        lastAdvancingPosition = 0
    }



    func setMuted(_ muted: Bool) {
        guard let mpv = mpv else { return }
        var flag: Int32 = muted ? 1 : 0
        let result = mpv_set_property(mpv, "mute", MPV_FORMAT_FLAG, &flag)
        if result < 0 {
            print("MPV: Failed to set mute: \(result)")
        }
    }

    var isMuted: Bool {
        guard let mpv = mpv else { return false }
        var flag: Int32 = 0
        mpv_get_property(mpv, "mute", MPV_FORMAT_FLAG, &flag)
        return flag != 0
    }

    /// Display aspect ratio (width / height) of the current video as reported
    /// by mpv, which folds in the stream's sample aspect ratio. `nil` while no
    /// video is loaded or the aspect is unknown. Used by the PixelBuffer
    /// renderer: only frames decoded in hardware carry their own aspect (#152).
    var videoDisplayAspect: Double? {
        guard let mpv = mpv else { return nil }
        var aspect: Double = 0
        guard mpv_get_property(mpv, "video-params/aspect", MPV_FORMAT_DOUBLE, &aspect) >= 0,
              aspect.isFinite, aspect > 0 else { return nil }
        return aspect
    }

    func getVideoInfo() -> (codec: String?, width: Int?, height: Int?, hwdec: String?, audioChannels: String?, droppedFrames: Int64, gamma: String?, fps: Double) {
        guard let mpv = mpv else { return (nil, nil, nil, nil, nil, 0, nil, 0) }

        var codec: String?
        var width: Int?
        var height: Int?
        var hwdec: String?
        var audioChannels: String?

        if let cString = mpv_get_property_string(mpv, "video-codec") {
            codec = String(cString: cString)
            mpv_free(cString)
        }

        var w: Int64 = 0
        if mpv_get_property(mpv, "width", MPV_FORMAT_INT64, &w) >= 0 {
            width = Int(w)
        }

        var h: Int64 = 0
        if mpv_get_property(mpv, "height", MPV_FORMAT_INT64, &h) >= 0 {
            height = Int(h)
        }

        if let cString = mpv_get_property_string(mpv, "hwdec-current") {
            hwdec = String(cString: cString)
            mpv_free(cString)
        }

        if let cString = mpv_get_property_string(mpv, "audio-params/channel-count") {
            let count = String(cString: cString)
            mpv_free(cString)
            if let n = Int(count) {
                switch n {
                case 1: audioChannels = "Mono"
                case 2: audioChannels = "Stereo"
                case 6: audioChannels = "5.1"
                case 8: audioChannels = "7.1"
                default: audioChannels = "\(n)ch"
                }
            }
        }

        var droppedFrames: Int64 = 0
        mpv_get_property(mpv, "frame-drop-count", MPV_FORMAT_INT64, &droppedFrames)

        // Color transfer function (e.g. "pq", "hlg", "bt.1886") for HDR display mode matching
        var gamma: String?
        if let cString = mpv_get_property_string(mpv, "video-params/gamma") {
            gamma = String(cString: cString)
            mpv_free(cString)
        }

        // Frame rate for display mode matching
        var fps: Double = 0
        mpv_get_property(mpv, "container-fps", MPV_FORMAT_DOUBLE, &fps)

        return (codec, width, height, hwdec, audioChannels, droppedFrames, gamma, fps)
    }

    /// mpv's side of the Video panel; nil until a video is playing.
    func videoStats() async -> VideoStats? {
        await withCheckedContinuation { continuation in
            videoStatsQueue.async { [self] in
                continuation.resume(returning: readVideoStats())
            }
        }
    }

    private func readVideoStats() -> VideoStats? {
        guard !isDestroyed, let codec = stringProperty("video-codec") else { return nil }
        var stats = VideoStats()
        stats.codec = codec
        stats.width = doubleProperty("width").map { Int($0) }
        stats.height = doubleProperty("height").map { Int($0) }
        // Frames decoded in hardware have their real format in "hw-pixelformat".
        stats.pixelFormat = stringProperty("video-params/hw-pixelformat") ?? stringProperty("video-params/pixelformat")
        stats.primaries = stringProperty("video-params/primaries")
        stats.gamma = stringProperty("video-params/gamma")
        stats.isInterlaced = stringProperty("video-frame-info/interlaced") == "yes"
        stats.isDeinterlacing = stringProperty("deinterlace-active") == "yes"
        stats.containerFps = doubleProperty("container-fps").flatMap { $0 > 0 ? $0 : nil }
        stats.timestampFps = doubleProperty("estimated-vf-fps").flatMap { $0 > 0 ? $0 : nil }
        stats.bitrate = doubleProperty("video-bitrate")
        stats.hwdec = stringProperty("hwdec-current")
        stats.droppedFrames = Int64(doubleProperty("frame-drop-count") ?? 0)
        stats.isPaused = stringProperty("pause") == "yes" || stringProperty("paused-for-cache") == "yes"
        stats.avSync = doubleProperty("avsync")
        stats.bufferedSeconds = doubleProperty("demuxer-cache-duration")
        stats.health = streamHealth.withLock { $0 }
        return stats
    }

    func getTrackList() -> [MPVTrack] {
        guard let mpv = mpv else { return [] }

        var count: Int64 = 0
        mpv_get_property(mpv, "track-list/count", MPV_FORMAT_INT64, &count)

        var tracks: [MPVTrack] = []
        for i in 0..<Int(count) {
            var trackId: Int64 = 0
            mpv_get_property(mpv, "track-list/\(i)/id", MPV_FORMAT_INT64, &trackId)

            var type: String?
            if let cString = mpv_get_property_string(mpv, "track-list/\(i)/type") {
                type = String(cString: cString)
                mpv_free(cString)
            }
            guard let trackType = type else { continue }

            var title: String?
            if let cString = mpv_get_property_string(mpv, "track-list/\(i)/title") {
                title = String(cString: cString)
                mpv_free(cString)
            }

            var lang: String?
            if let cString = mpv_get_property_string(mpv, "track-list/\(i)/lang") {
                lang = String(cString: cString)
                mpv_free(cString)
            }

            var codec: String?
            if let cString = mpv_get_property_string(mpv, "track-list/\(i)/codec") {
                codec = String(cString: cString)
                mpv_free(cString)
            }

            var channels: String?
            if let cString = mpv_get_property_string(mpv, "track-list/\(i)/demux-channel-count") {
                channels = String(cString: cString)
                mpv_free(cString)
            }

            var bitrate: Int64 = 0
            mpv_get_property(mpv, "track-list/\(i)/demux-bitrate", MPV_FORMAT_INT64, &bitrate)

            var selected: Int32 = 0
            mpv_get_property(mpv, "track-list/\(i)/selected", MPV_FORMAT_FLAG, &selected)

            var visualImpaired: Int32 = 0
            mpv_get_property(mpv, "track-list/\(i)/visual-impaired", MPV_FORMAT_FLAG, &visualImpaired)

            var hearingImpaired: Int32 = 0
            mpv_get_property(mpv, "track-list/\(i)/hearing-impaired", MPV_FORMAT_FLAG, &hearingImpaired)

            tracks.append(MPVTrack(
                id: Int(trackId),
                type: trackType,
                title: title,
                lang: lang,
                codec: codec,
                channels: channels,
                bitrate: bitrate > 0 ? Int(bitrate) : nil,
                isSelected: selected != 0,
                isVisualImpaired: visualImpaired != 0,
                isHearingImpaired: hearingImpaired != 0
            ))
        }
        return tracks
    }

    private var isChangingTrack = false

    func setAudioTrack(_ trackId: Int) {
        guard let mpv = mpv else { return }
        isChangingTrack = true
        var value = Int64(trackId)
        mpv_set_property(mpv, "aid", MPV_FORMAT_INT64, &value)
        // Allow enough time for mpv to reconfigure audio on non-seekable streams
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            self?.isChangingTrack = false
        }
    }

    /// mpv's auto-selection ignores the visual/hearing-impaired flags, so a
    /// DVB audio-description stream listed first in the PMT wins by track id.
    /// Move to the regular mix when one exists (issue: Harry Potter commentary).
    private func avoidAccessibilityAudioTrackIfNeeded() {
        guard let mpv = mpv else { return }
        let tracks = getTrackList()
        guard let targetId = MPVTrack.regularAudioTrackToSelect(in: tracks) else { return }
        let selected = tracks.first { $0.type == "audio" && $0.isSelected }
        print("MPV: Auto-selected audio track \(selected?.id ?? -1) is an accessibility track, switching to \(targetId)")
        var value = Int64(targetId)
        mpv_set_property(mpv, "aid", MPV_FORMAT_INT64, &value)
    }

    func getSubtitleText() -> String? {
        guard let mpv = mpv else { return nil }
        guard let cString = mpv_get_property_string(mpv, "sub-text") else { return nil }
        let text = String(cString: cString)
        mpv_free(cString)
        return text.isEmpty ? nil : text
    }

    func setSubtitleTrack(_ trackId: Int?) {
        guard let mpv = mpv else { return }
        if let trackId = trackId {
            var value = Int64(trackId)
            mpv_set_property(mpv, "sid", MPV_FORMAT_INT64, &value)
        } else {
            mpv_set_property_string(mpv, "sid", "no")
        }
    }

    private var hasLoggedVideoInfo = false

    private func logVideoInfo(_ info: (codec: String?, width: Int?, height: Int?, hwdec: String?, audioChannels: String?, droppedFrames: Int64, gamma: String?, fps: Double)) {
        guard !hasLoggedVideoInfo, info.codec != nil else { return }
        hasLoggedVideoInfo = true

        var details: [String] = []
        if let w = info.width, let h = info.height {
            details.append("\(w)x\(h)")
        }
        if let codec = info.codec {
            details.append(codec)
        }
        if let hw = info.hwdec, !hw.isEmpty, hw != "no" {
            details.append("hwdec: \(hw)")
        } else {
            details.append("swdec")
        }
        if let audio = info.audioChannels {
            details.append(audio)
        }

        recordPlayback(.event, "Video: \(details.joined(separator: " · "))")
    }

    func setup(errorBinding: Binding<String?>?, isRecordingInProgress: Bool = false, recordingStartTime: Date? = nil, preferKeyframeSeek: Bool = false) -> Bool {
        self.errorBinding = errorBinding
        self.isRecordingInProgress = isRecordingInProgress
        self.recordingStartTime = recordingStartTime
        self.preferKeyframeSeek = preferKeyframeSeek

        // Create MPV
        mpv = mpv_create()
        guard let mpv = mpv else {
            print("MPV: Failed to create context")
            return false
        }

        // Video output: mpv hands decoded frames to an AVSampleBufferDisplayLayer
        // (via MPVPixelBufferBridge), which also gives us native Picture-in-Picture.
        mpv_set_option_string(mpv, "vo", "pixelbuffer")

        // Keep video letterboxed to source aspect ratio across view size changes.
        mpv_set_option_string(mpv, "keepaspect", "yes")

        // Enable yt-dlp for direct YouTube URL support (optional)
        mpv_set_option_string(mpv, "ytdl", "no")

        // Disable ALL Lua scripts — LuaJIT's JIT compiler generates code at runtime
        // that violates macOS hardened runtime code signing (SIGKILL Code Signature Invalid).
        // Each built-in script must be disabled individually; load-scripts only affects external ones.
        mpv_set_option_string(mpv, "load-scripts", "no")
        mpv_set_option_string(mpv, "osc", "no")
        mpv_set_option_string(mpv, "load-stats-overlay", "no")
        mpv_set_option_string(mpv, "load-console", "no")
        mpv_set_option_string(mpv, "load-auto-profiles", "no")
        mpv_set_option_string(mpv, "load-select", "no")
        mpv_set_option_string(mpv, "load-commands", "no")
        mpv_set_option_string(mpv, "load-context-menu", "no")
        mpv_set_option_string(mpv, "load-positioning", "no")
        mpv_set_option_string(mpv, "input-default-bindings", "no")

        // Hardware decoding for H.264, HEVC and AV1; anything else is decoded in
        // software. `videotoolbox` shows the decoder's own frames without copying
        // them. Not `auto-safe`: it also tries `videotoolbox-copy` before software,
        // and since mpv doesn't decode refused packets again with the fallback
        // setting below, a stream VideoToolbox refuses (interlaced H.264 on some
        // devices) would start one keyframe later.
        mpv_set_option_string(mpv, "hwdec", "videotoolbox")
        mpv_set_option_string(mpv, "hwdec-codecs", "h264,hevc,av1")
        // Allow more hw decode failures before permanent fallback to software.
        // Live MPEG-TS streams start mid-GOP without SPS/PPS, causing initial
        // VideoToolbox errors. Default threshold is too low — mpv falls back to
        // software permanently before the first IDR frame arrives.
        mpv_set_option_string(mpv, "vd-lavc-software-fallback", "600")

        // Deinterlacing (#142) — DVB/ATSC broadcasts are frequently interlaced
        // (1080i50, 576i50, 1080i60). Without a deinterlacer these show combing
        // and judder, worst during sport. `auto` (the default preference) only
        // filters streams flagged as interlaced, so progressive channels are
        // passed through unchanged. Field parity is taken from the stream.
        // Note: on Apple platforms there is no VideoToolbox deinterlacer, so
        // mpv runs the filter in software — hardware-decoded frames are
        // downloaded automatically when the filter kicks in.
        let deinterlaceMode = UserPreferences.load().deinterlaceMode
        mpv_set_option_string(mpv, "deinterlace", deinterlaceMode.mpvValue)
        mpv_set_option_string(mpv, "deinterlace-field-parity", "auto")

        // CPU threading for software decode (MPV recommends max 16)
        let threadCount = min(ProcessInfo.processInfo.processorCount * 2, 16)
        mpv_set_option_string(mpv, "vd-lavc-threads", "\(threadCount)")

        // Keep player open
        mpv_set_option_string(mpv, "keep-open", "yes")
        mpv_set_option_string(mpv, "idle", "yes")

        // Frame dropping — allow mpv to drop frames when video can't keep up with audio
        // Prevents progressive A/V desync on slower hardware (e.g. 4K HEVC on older Apple TV)
        mpv_set_option_string(mpv, "framedrop", "vo")

        // Buffering for streaming - wait for video to buffer before starting
        mpv_set_option_string(mpv, "cache", "yes")
        mpv_set_option_string(mpv, "cache-secs", "120")
        mpv_set_option_string(mpv, "cache-pause-initial", "yes")
        mpv_set_option_string(mpv, "demuxer-max-bytes", "150MiB")
        mpv_set_option_string(mpv, "demuxer-max-back-bytes", "150MiB")
        mpv_set_option_string(mpv, "demuxer-seekable-cache", "yes")
        mpv_set_option_string(mpv, "cache-pause-wait", "1")       // Shorter pause to avoid visible glitches
        mpv_set_option_string(mpv, "cache-pause", "yes")          // Pause and rebuffer on underrun (prevents choppy live streams)
        mpv_set_option_string(mpv, "demuxer-readahead-secs", "60")

        // Network
        mpv_set_option_string(mpv, "network-timeout", "30")
        // mpv 0.42 turns tls-verify on by default, but the gnutls build used by
        // MPVKit has no CA store on iOS/tvOS, so every HTTPS stream would fail.
        // Keep the pre-0.42 behaviour.
        mpv_set_option_string(mpv, "tls-verify", "no")
        mpv_set_option_string(mpv, "stream-lavf-o", "reconnect=1,reconnect_streamed=1,reconnect_delay_max=3")
        if isRecordingInProgress {
            // Growing file: reopen HTTP connection on EOF to pick up new bytes
            // (NextPVR TS). Equivalent to growing_file=1 in stream-lavf-o but
            // applies regardless of URL extension.
            mpv_set_option_string(mpv, "stream-lavf-growing-file", "yes")
            // Demuxer retries on EOF so playback continues past the current
            // write edge (TS recordings). Harmless for HLS (native handling).
            mpv_set_option_string(mpv, "demuxer-force-retry-eof", "yes")
            mpv_set_option_string(mpv, "cache-pause-initial", "no")
            // force-seekable is applied per-URL inside loadURL() — only HLS
            // needs it (playlists are marked non-seekable by the demuxer).
            // Applying it globally caused TS growing-file streams to stall at
            // the write edge waiting for bytes that hadn't been written yet.
        }

        // Audio
        #if os(macOS)
        // avfoundation is listed as a fallback: some macOS versions fail to open
        // coreaudio for multichannel (5.1/7.1) sources with "unable to set the
        // input channel layout on the audio unit" (bad channel map built from
        // the source layout tag), which leaves playback silent. mpv tries each
        // driver in order and moves on if one fails to open.
        mpv_set_option_string(mpv, "ao", "coreaudio,avfoundation")
        mpv_set_option_string(mpv, "audio-buffer", "0.5")  // Larger buffer on macOS to avoid coreaudio race with raw TS streams
        mpv_set_option_string(mpv, "audio-wait-open", "0.5")  // Delay opening audio device until data is ready (prevents NULL buffer crash with raw TS streams)
        #else
        // iOS/tvOS (#209): AVFoundation (AVSampleBufferAudioRenderer) first.
        // It hands the source layout to the system, which downmixes to the
        // route itself, and never asks the route for its channel layout,
        // which audiounit does and which fails on tvOS 26.4 (no audio at all
        // in stock mpv; MPVKit patch 0006 falls back to stereo instead).
        // audiounit stays as the fallback if avfoundation fails to open.
        mpv_set_option_string(mpv, "ao", "avfoundation,audiounit")
        #if os(tvOS)
        mpv_set_option_string(mpv, "audio-buffer", "0.5")
        mpv_set_option_string(mpv, "audio-wait-open", "0.5")
        #else
        mpv_set_option_string(mpv, "audio-buffer", "0.2")
        #endif
        #endif
        let audioChannels = UserPreferences.load().audioChannels
        mpv_set_option_string(mpv, "audio-channels", audioChannels)
        mpv_set_option_string(mpv, "volume", "100")
        mpv_set_option_string(mpv, "audio-fallback-to-null", "yes")
        mpv_set_option_string(mpv, "audio-stream-silence", "no")

        // Seeking - precise seeks for better audio sync with external audio tracks
        mpv_set_option_string(mpv, "hr-seek", "yes")

        // Subtitles: start with no subtitle selected; user picks from settings panel.
        // Subtitles: use custom SwiftUI overlay across all renderers.
        // Keep mpv subtitle decoding enabled via sid, but disable native drawing.
        mpv_set_option_string(mpv, "sid", "no")
        mpv_set_option_string(mpv, "sub-visibility", "no")

        // Disable MPV's built-in OSD (seek bar, etc.) — we use our own SwiftUI overlay
        mpv_set_option_string(mpv, "osd-level", "0")

        // Dithering - disabled on GLES 2.0 (tvOS/iOS) to avoid INVALID_ENUM texture errors
        // in dumb mode. Content is 8-bit SDR to 8-bit display, so dithering has no effect.
        #if os(macOS)
        mpv_set_option_string(mpv, "dither", "ordered")
        #else
        mpv_set_option_string(mpv, "dither", "no")
        #endif

        // Demuxer
        mpv_set_option_string(mpv, "demuxer", "lavf")
        mpv_set_option_string(mpv, "demuxer-lavf-probe-info", "auto")
        mpv_set_option_string(mpv, "demuxer-lavf-analyzeduration", "3000000")

        // Initialize MPV
        let initResult = mpv_initialize(mpv)
        guard initResult >= 0 else {
            print("MPV: Failed to initialize, error: \(initResult)")
            return false
        }

        print("MPV: Initialized successfully")

        // Info-level logs go to the Event Log's playback session (stream
        // open, chosen tracks, AO/VO setup, reconnects, why playback ended);
        // only error/fatal are printed to the console. ffmpeg's own chatter
        // (HLS segment opens) is at mpv's verbose level, so live HLS doesn't
        // flood the log buffer. Catch-up (#119) gets verbose logging
        // instead — temporary, for diagnosing the still-unexplained ~25s
        // seek stall (ruled out: decode-error recovery, the seek command
        // and position-poll blocking the main thread, the PixelBuffer
        // render bridge, and an Authorization header on the Range request —
        // none of those reproduce it). This should surface exactly which
        // internal step (cache fill, demuxer probe, stream reopen, ...) is
        // slow.
        mpv_request_log_messages(mpv, preferKeyframeSeek ? "v" : "info")

        // Observe eof-reached so we know when playback finishes
        // (keep-open=yes prevents MPV_EVENT_END_FILE from firing on EOF)
        mpv_observe_property(mpv, 0, "eof-reached", MPV_FORMAT_FLAG)
        // Buffering stalls, for the playback session log.
        mpv_observe_property(mpv, 0, "paused-for-cache", MPV_FORMAT_FLAG)

        // Start event loop
        startEventLoop()

        return true
    }

    func loadURL(_ url: URL) {
        loadURL(url, isFallbackAttempt: false)
    }

    func setStreamHeaders(_ headers: [String: String]) {
        streamHeaders = headers
        applyHTTPHeaders()
    }

    private func loadURL(_ url: URL, isFallbackAttempt: Bool) {
        guard let mpv = mpv else {
            print("MPV: No context available")
            return
        }

        let urlString = url.absoluteString
        currentURL = url
        currentURLPath = url.path
        if !isFallbackAttempt {
            sourceURL = url
            hasTriedMasterPlaylistFallback = false
            masterVariantCandidates = []
            failedVariantURLs.removeAll()
            recoveryVariantCursor = 0
        }
        if isLikelyUnstableLiveHLS(url) {
            applyLiveHLSProfileIfNeeded(mpv: mpv)
        }
        applyHTTPHeaders()
        print("MPV: Loading URL: \(urlString)")
        startPlaybackSessionIfNeeded(url: url)
        recordPlayback(.event, "Loading \(LogRedactor.redact(url: url))\(isFallbackAttempt ? " (fallback)" : "")")

        let ext = url.pathExtension.lowercased()
        if isRecordingInProgress && ext == "m3u8" {
            mpv_set_property_string(mpv, "demuxer-lavf-o", "live_start_index=0")
            mpv_set_property_string(mpv, "stream-lavf-o", "reconnect=1,reconnect_streamed=1,reconnect_delay_max=3")
            // HLS playlists are marked non-seekable by the demuxer; enable
            // seeking within the available segment window.
            mpv_set_property_string(mpv, "force-seekable", "yes")
        } else if ext == "ts" || (isRecordingInProgress && ext != "m3u8") {
            // .ts or any non-HLS in-progress stream (e.g. NextPVR's extensionless
            // /live?recording=X endpoint serves MPEG-TS). Treat as growing file.
            mpv_set_property_string(mpv, "demuxer-lavf-o", "fflags=+genpts+igndts")
            mpv_set_property_string(mpv, "force-seekable", "no")
        } else {
            mpv_set_property_string(mpv, "demuxer-lavf-o", "")
            mpv_set_property_string(mpv, "force-seekable", "no")
        }

        let command = "loadfile \"\(urlString)\" replace"
        let result = mpv_command_string(mpv, command)
        if result < 0 {
            let errorStr = String(cString: mpv_error_string(result))
            print("MPV: loadfile command failed: \(errorStr) (\(result))")
            recordPlayback(.error, "loadfile failed: \(errorStr) (\(result))")
        } else {
            print("MPV: loadfile command sent successfully")
        }
    }

    private func applyHTTPHeaders() {
        guard let mpv else { return }
        let headerString = streamHeaders
            .map { "\($0.key): \($0.value)" }
            .joined(separator: ",")
        mpv_set_property_string(mpv, "http-header-fields", headerString)
    }

    func play() {
        guard let mpv = mpv else { return }
        var flag: Int32 = 0
        let result = mpv_set_property(mpv, "pause", MPV_FORMAT_FLAG, &flag)
        if result < 0 {
            print("MPV: Failed to unpause: \(result)")
        } else if isPausedFlagChange(to: false) {
            recordPlayback(.event, "Resumed")
        }
    }

    func pause() {
        guard let mpv = mpv else { return }
        var flag: Int32 = 1
        let result = mpv_set_property(mpv, "pause", MPV_FORMAT_FLAG, &flag)
        if result < 0 {
            print("MPV: Failed to pause: \(result)")
        } else if isPausedFlagChange(to: true) {
            recordPlayback(.event, "Paused")
        }
    }

    var isPaused: Bool {
        guard let mpv = mpv else { return true }
        var flag: Int32 = 0
        mpv_get_property(mpv, "pause", MPV_FORMAT_FLAG, &flag)
        return flag != 0
    }

    private func startEventLoop() {
        eventLoopGroup.enter()
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            defer { self?.eventLoopGroup.leave() }
            while let strongSelf = self, !strongSelf.isDestroyed, let mpv = strongSelf.mpv {
                guard let event = mpv_wait_event(mpv, 0.5) else { continue }
                if strongSelf.isDestroyed { break }
                strongSelf.handleEvent(event.pointee)

                if event.pointee.event_id == MPV_EVENT_SHUTDOWN {
                    break
                }
            }
            print("MPV: Event loop ended")
        }
    }

    /// Writes which audio output opened, and with what layout, to the event
    /// log whenever it changes (#209), so a silent fallback from avfoundation
    /// to audiounit shows up when testing on a device.
    private func logAudioOutputIfChanged() {
        guard let output = stringProperty("current-ao") else { return }
        let layout = stringProperty("audio-out-params/hr-channels")
        let description = layout.map { "\(output) (\($0))" } ?? output
        guard description != lastAudioOutput else { return }
        lastAudioOutput = description
        print("MPV: audio output = \(description)")
        recordPlayback(.event, "Audio output: \(description)")
    }

    private func stringProperty(_ name: String) -> String? {
        guard let mpv, let cString = mpv_get_property_string(mpv, name) else { return nil }
        defer { mpv_free(cString) }
        let value = String(cString: cString)
        return value.isEmpty ? nil : value
    }

    private func doubleProperty(_ name: String) -> Double? {
        guard let mpv else { return nil }
        var value: Double = 0
        guard mpv_get_property(mpv, name, MPV_FORMAT_DOUBLE, &value) >= 0, value.isFinite else { return nil }
        return value
    }

    private func handleEvent(_ event: mpv_event) {
        switch event.event_id {
        case MPV_EVENT_LOG_MESSAGE:
            if let msg = event.data?.assumingMemoryBound(to: mpv_event_log_message.self).pointee,
               let text = msg.text {
                let logText = String(cString: text).trimmingCharacters(in: .whitespacesAndNewlines)
                let level = msg.level.map { String(cString: $0) } ?? "info"
                let prefix = msg.prefix.map { String(cString: $0) } ?? "mpv"
                streamHealth.withLock { $0.logged(level: level, prefix: prefix, text: logText) }
                if Self.belongsInPlaybackLog(logText) {
                    recordPlayback(PlaybackLogLevel(mpvLevel: level), "[\(prefix)] \(logText)")
                }
                if (level == "error" || level == "fatal"),
                   !logText.isEmpty,
                   !logText.hasPrefix("Set property:"),
                   shouldEmitMPVLog(level: level, text: logText) {
                    print("MPV [\(level)]: \(logText)")
                } else if preferKeyframeSeek,
                          !logText.isEmpty,
                          !logText.hasPrefix("Set property:"),
                          shouldEmitMPVLog(level: level, text: logText) {
                    // Temporary (#119): mpv_request_log_messages is bumped to
                    // "v" for catch-up above — print everything else here too
                    // (cache/demuxer/stream-open progress) so the next device
                    // capture shows which internal step the ~25s stall is
                    // actually stuck in.
                    print("MPV [\(level)]: \(logText)")
                }

                // mpv errors reach the Event Log through the playback
                // session above (a session with errors counts as a problem).

                // Capture HTTP errors for on-screen display.
                // Prefer HTTP errors (e.g. "503 Service Unavailable") over generic
                // "Failed to open" messages that follow.
                if !isChangingTrack {
                    if level == "warn" && logText.contains("HTTP error") {
                        lastPlaybackError = logText
                    } else if level == "error" && lastPlaybackError == nil {
                        if logText.contains("Failed to open") || logText.contains("Failed to recognize") {
                            lastPlaybackError = logText
                        }
                    }
                }

                if level == "error", !isChangingTrack, tryNextVariantAfterSegmentError(logText) {
                    return
                }

                // Detect hardware decoding surface failures on iOS/tvOS for
                // VideoToolbox formats the device can't hand over
                // (e.g. p010 for 10-bit HDR, or some 4K HEVC streams).
                // Fall back to videotoolbox-copy which copies frames to CPU memory.
                #if !os(macOS)
                if !hasTriedHwdecCopy && level == "error" && (
                    logText.contains("texture") ||
                    logText.contains("hardware decod") ||
                    logText.contains("surface failed")
                ) {
                    hasTriedHwdecCopy = true
                    print("MPV: Hardware texture failure — falling back to videotoolbox-copy")
                    mpv_set_property_string(mpv, "hwdec", "videotoolbox-copy")
                    hasLoggedVideoInfo = false  // Re-log video info after hwdec change
                    recordPlayback(.warn, "Hardware decoding fallback → videotoolbox-copy")
                }

                // Some live HLS feeds repeatedly fail VT init (err=-12906) before
                // eventually falling back to software. Disable hwdec early for this
                // session to reduce startup stalls and repeated decoder churn.
                if !hasDisabledHwdecForSession && level == "error" &&
                    logText.contains("Failed setup for format videotoolbox_vld") {
                    hasDisabledHwdecForSession = true
                    mpv_set_property_string(mpv, "hwdec", "no")
                    print("MPV: Disabled hwdec for this session after repeated VT init failures")
                    recordPlayback(.warn, "Hardware decoding disabled after VideoToolbox setup failures")
                }
                #endif
            }

        case MPV_EVENT_START_FILE:
            print("MPV: Starting file")
            recordPlayback(.event, "Opening stream")
            streamHealth.withLock { $0.streamOpened() }

        case MPV_EVENT_SEEK:
            streamHealth.withLock { $0.seekStarted() }

        case MPV_EVENT_FILE_LOADED:
            print("MPV: File loaded successfully")
            recordPlayback(.event, "Stream opened: \(streamSummary())")
            avoidAccessibilityAudioTrackIfNeeded()

        case MPV_EVENT_PLAYBACK_RESTART:
            print("MPV: Playback started/restarted")
            recordPlayback(.event, "Playback started")
            streamHealth.withLock { $0.playbackStarted() }
            let info = getVideoInfo()
            DispatchQueue.main.async { [weak self] in
                self?.onVideoInfoUpdate?(info.codec, info.height, info.hwdec, info.audioChannels, info.droppedFrames, info.gamma, info.fps)
                self?.onPlaybackRestarted?()
                if let self = self, info.codec != nil {
                    self.logVideoInfo(info)
                }
            }

        case MPV_EVENT_AUDIO_RECONFIG:
            print("MPV: Audio reconfigured")
            logAudioOutputIfChanged()

        case MPV_EVENT_VIDEO_RECONFIG:
            print("MPV: Video reconfigured")
            if let params = videoOutputSummary() {
                recordPlayback(.event, "Video output: \(params)")
            }

        case MPV_EVENT_END_FILE:
            if let data = event.data?.assumingMemoryBound(to: mpv_event_end_file.self).pointee {
                let reason = data.reason
                print("MPV: Playback ended (reason: \(reason))")
                let errorSuffix = reason == MPV_END_FILE_REASON_ERROR
                    ? ": \(String(cString: mpv_error_string(data.error)))" : ""
                recordPlayback(
                    reason == MPV_END_FILE_REASON_ERROR ? .error : .event,
                    "Stream ended (\(Self.endFileReasonName(reason)))\(errorSuffix)"
                )
                if reason == MPV_END_FILE_REASON_EOF {
                    if shouldIgnoreEOFAsTransientLiveHLS() {
                        print("MPV: Ignoring transient EOF for live HLS stream")
                        recoverLiveHLSAfterEOFIfNeeded()
                        return
                    }
                    // Normal end of file - video finished playing
                    print("MPV: Video playback completed naturally")
                    DispatchQueue.main.async { [weak self] in
                        self?.onPlaybackEnded?()
                    }
                } else if reason == MPV_END_FILE_REASON_ERROR {
                    let error = data.error
                    let errorStr = String(cString: mpv_error_string(error))
                    // Ignore transient errors during audio/subtitle track changes —
                    // mpv may internally seek to resync, which fails on non-seekable streams.
                    if isChangingTrack {
                        print("MPV: Ignoring error during track change: \(errorStr)")
                        return
                    }
                    if tryMasterPlaylistFallbackIfNeeded() {
                        return
                    }
                    if shouldAutoRecoverLiveHLSOnError(errorText: errorStr) {
                        print("MPV: Recovering live HLS stream after error: \(errorStr)")
                        recoverLiveHLSAfterFailureIfNeeded()
                        return
                    }
                    let detail = lastPlaybackError ?? errorStr
                    print("MPV: Playback error: \(errorStr)")
                    endPlaybackSession(.failed(LogRedactor.redact(detail)))

                    // Show error on screen
                    DispatchQueue.main.async { [weak self] in
                        self?.errorBinding?.wrappedValue = detail
                    }
                    lastPlaybackError = nil
                }
            }

        case MPV_EVENT_PROPERTY_CHANGE:
            if let prop = event.data?.assumingMemoryBound(to: mpv_event_property.self).pointee {
                let name = String(cString: prop.name)
                if name == "paused-for-cache",
                   prop.format == MPV_FORMAT_FLAG,
                   let flag = prop.data?.assumingMemoryBound(to: Int32.self).pointee {
                    let buffering = flag != 0
                    if buffering != lastPausedForCache {
                        lastPausedForCache = buffering
                        if buffering { streamHealth.withLock { $0.bufferingStarted() } }
                        recordPlayback(.event, buffering ? "Buffering (cache empty)" : "Buffering finished")
                    }
                    return
                }
                if name == "eof-reached",
                   prop.format == MPV_FORMAT_FLAG,
                   let flag = prop.data?.assumingMemoryBound(to: Int32.self).pointee,
                   flag != 0 {
                    if isChangingTrack {
                        print("MPV: Ignoring eof-reached during track change")
                        return
                    }
                    if shouldIgnoreEOFAsTransientLiveHLS() {
                        print("MPV: Ignoring eof-reached for live HLS stream")
                        recoverLiveHLSAfterEOFIfNeeded()
                        return
                    }
                    print("MPV: EOF reached (keep-open)")
                    recordPlayback(.event, "End of stream reached")
                    DispatchQueue.main.async { [weak self] in
                        self?.onPlaybackEnded?()
                    }
                }
            }

        case MPV_EVENT_SHUTDOWN:
            print("MPV: Shutdown event received")

        case MPV_EVENT_NONE:
            break

        default:
            print("MPV: Event \(event.event_id.rawValue)")
        }
    }

    private func tryMasterPlaylistFallbackIfNeeded() -> Bool {
        guard !hasTriedMasterPlaylistFallback, let url = currentURL else { return false }
        guard url.pathExtension.lowercased() == "m3u8" else { return false }
        guard url.lastPathComponent.lowercased().contains("master") else { return false }
        hasTriedMasterPlaylistFallback = true

        Task { [weak self] in
            guard let self else { return }
            let variants = await self.resolvePreferredVariantURLs(from: url)
            let reachableVariants = await self.filterReachableVariantURLs(variants)
            let usableVariants = reachableVariants.isEmpty ? variants : reachableVariants
            guard let mediaURL = usableVariants.first, mediaURL != url else {
                return
            }
            self.masterVariantCandidates = usableVariants
            self.failedVariantURLs.removeAll()
            self.recoveryVariantCursor = 0

            self.recordPlayback(.warn, "Master playlist fallback → \(LogRedactor.pathAndQuery(of: mediaURL))")

            self.loadURL(mediaURL, isFallbackAttempt: true)
        }

        return true
    }

    private func resolvePreferredVariantURLs(from masterURL: URL) async -> [URL] {
        do {
            let (data, _) = try await URLSession.shared.data(from: masterURL)
            guard let content = String(data: data, encoding: .utf8) else { return [] }
            guard content.contains("#EXT-X-STREAM-INF") else { return [] }

            let lines = content
                .split(whereSeparator: \.isNewline)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            var candidates: [(url: URL, score: Int, bandwidth: Int)] = []
            var pendingInf: String?

            for line in lines {
                if line.hasPrefix("#EXT-X-STREAM-INF:") {
                    pendingInf = String(line.dropFirst("#EXT-X-STREAM-INF:".count))
                    continue
                }
                guard let inf = pendingInf else { continue }
                if line.isEmpty || line.hasPrefix("#") { continue }
                guard let variantURL = URL(string: line, relativeTo: masterURL)?.absoluteURL else {
                    pendingInf = nil
                    continue
                }

                let attrs = parseHLSAttributes(inf)
                let codecs = (attrs["CODECS"] ?? "").lowercased()
                let bandwidth = Int(attrs["BANDWIDTH"] ?? "") ?? 0
                var score = 0

                if codecs.contains("avc1") { score += 100 }
                if codecs.contains("hvc1") || codecs.contains("hev1") || codecs.contains("av01") { score -= 100 }
                if codecs.contains("mp4a") { score += 10 }

                candidates.append((variantURL, score, bandwidth))
                pendingInf = nil
            }

            let avcCandidates = candidates
                .filter { $0.score > 0 } // AVC + audio preferred

            // Prefer a conservative bitrate for unstable live HLS.
            // In practice this is often much more resilient than forcing the top variant.
            let conservativeCap = 2_500_000
            if let underCap = avcCandidates
                .filter({ $0.bandwidth > 0 && $0.bandwidth <= conservativeCap })
                .sorted(by: { $0.bandwidth > $1.bandwidth })
                .first {
                var ordered: [URL] = [underCap.url]
                ordered.append(contentsOf: avcCandidates
                    .filter { $0.url != underCap.url }
                    .sorted(by: { lhs, rhs in
                        if lhs.bandwidth == 0 { return false }
                        if rhs.bandwidth == 0 { return true }
                        return lhs.bandwidth < rhs.bandwidth
                    })
                    .map(\.url))
                return dedupeURLs(ordered)
            }

            if let lowestAVC = avcCandidates
                .sorted(by: { lhs, rhs in
                    if lhs.bandwidth == 0 { return false }
                    if rhs.bandwidth == 0 { return true }
                    return lhs.bandwidth < rhs.bandwidth
                })
                .first {
                var ordered: [URL] = [lowestAVC.url]
                ordered.append(contentsOf: avcCandidates
                    .filter { $0.url != lowestAVC.url }
                    .sorted(by: { $0.bandwidth < $1.bandwidth })
                    .map(\.url))
                return dedupeURLs(ordered)
            }

            return dedupeURLs(candidates
                .sorted { lhs, rhs in
                    if lhs.score != rhs.score { return lhs.score > rhs.score }
                    if lhs.bandwidth == 0 { return false }
                    if rhs.bandwidth == 0 { return true }
                    return lhs.bandwidth < rhs.bandwidth
                }
                .map(\.url))
        } catch {
            return []
        }
    }

    private func parseHLSAttributes(_ raw: String) -> [String: String] {
        var result: [String: String] = [:]
        let parts = splitCSVPreservingQuotedCommas(raw)
        for part in parts {
            let pieces = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: true)
            guard pieces.count == 2 else { continue }
            let key = String(pieces[0]).trimmingCharacters(in: .whitespacesAndNewlines)
            var value = String(pieces[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
                value.removeFirst()
                value.removeLast()
            }
            result[key] = value
        }
        return result
    }

    private func splitCSVPreservingQuotedCommas(_ text: String) -> [Substring] {
        var result: [Substring] = []
        var start = text.startIndex
        var index = text.startIndex
        var inQuotes = false

        while index < text.endIndex {
            let char = text[index]
            if char == "\"" {
                inQuotes.toggle()
            } else if char == ",", !inQuotes {
                result.append(text[start..<index])
                start = text.index(after: index)
            }
            index = text.index(after: index)
        }

        if start <= text.endIndex {
            result.append(text[start..<text.endIndex])
        }
        return result.filter { !$0.isEmpty }
    }

    private func shouldIgnoreEOFAsTransientLiveHLS() -> Bool {
        guard !isRecordingInProgress else { return false }
        guard let url = currentURL, url.pathExtension.lowercased() == "m3u8" else { return false }
        return !isCurrentStreamSeekable()
    }

    private func isCurrentStreamSeekable() -> Bool {
        guard let mpv else { return true }
        var flag: Int32 = 1
        if mpv_get_property(mpv, "seekable", MPV_FORMAT_FLAG, &flag) >= 0 {
            return flag != 0
        }
        return true
    }

    private func recoverLiveHLSAfterEOFIfNeeded() {
        print("MPV: Live HLS EOF detected, scheduling reload")
        recoverLiveHLSAfterFailureIfNeeded()
    }

    private func recoverLiveHLSAfterFailureIfNeeded() {
        guard let url = currentURL else { return }
        let now = Date()
        guard now.timeIntervalSince(lastLiveHLSReloadAt) >= 1.5 else { return }
        lastLiveHLSReloadAt = now
        let targetURL = nextRecoveryURL(current: url)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            print("MPV: Reloading live HLS stream after EOF (\(targetURL.absoluteString))")
            self.loadURL(targetURL, isFallbackAttempt: true)
        }
    }

    private func shouldAutoRecoverLiveHLSOnError(errorText: String) -> Bool {
        guard let url = currentURL, isLikelyUnstableLiveHLS(url) else { return false }
        let text = errorText.lowercased()
        return text.contains("timed out") ||
            text.contains("tls") ||
            text.contains("avformat_open_input() failed") ||
            text.contains("failed to recognize file format")
    }

    private func isLikelyUnstableLiveHLS(_ url: URL) -> Bool {
        guard !isRecordingInProgress else { return false }
        return url.pathExtension.lowercased() == "m3u8"
    }

    private func applyLiveHLSProfileIfNeeded(mpv: OpaquePointer) {
        guard !hasAppliedLiveHLSProfile else { return }
        hasAppliedLiveHLSProfile = true

        // Tune buffering/reconnect behavior for flaky live HLS feeds.
        // Goal: start faster and recover quickly rather than waiting for deep cache.
        mpv_set_property_string(mpv, "cache-secs", "12")
        mpv_set_property_string(mpv, "demuxer-readahead-secs", "6")
        mpv_set_property_string(mpv, "cache-pause-initial", "no")
        mpv_set_property_string(mpv, "cache-pause-wait", "0.2")
        mpv_set_property_string(mpv, "network-timeout", "12")
        mpv_set_property_string(mpv, "stream-lavf-o", "reconnect=1,reconnect_streamed=1,reconnect_delay_max=2")
        mpv_set_property_string(mpv, "hls-bitrate", "min")
        print("MPV: Applied live HLS low-latency recovery profile")
    }

    private func tryNextVariantAfterSegmentError(_ logText: String) -> Bool {
        guard logText.contains("hls: Error when loading first segment") else { return false }
        guard let current = currentURL else { return false }
        guard !masterVariantCandidates.isEmpty else { return false }

        failedVariantURLs.insert(current.absoluteString)
        guard let next = masterVariantCandidates.first(where: { !failedVariantURLs.contains($0.absoluteString) }) else {
            return false
        }

        print("MPV: Switching to next HLS variant after segment error: \(next.absoluteString)")
        loadURL(next, isFallbackAttempt: true)
        return true
    }

    private func dedupeURLs(_ urls: [URL]) -> [URL] {
        var seen: Set<String> = []
        var result: [URL] = []
        for url in urls {
            let key = url.absoluteString
            if seen.insert(key).inserted {
                result.append(url)
            }
        }
        return result
    }

    private func filterReachableVariantURLs(_ urls: [URL]) async -> [URL] {
        guard !urls.isEmpty else { return [] }
        var out: [URL] = []
        for url in urls {
            if await sanityCheckVariantPlaylist(url) {
                out.append(url)
            }
        }
        return out
    }

    private func sanityCheckVariantPlaylist(_ url: URL) async -> Bool {
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 4
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else {
                return false
            }
            guard let body = String(data: data, encoding: .utf8) else { return false }
            return body.contains("#EXTINF")
        } catch {
            return false
        }
    }

    private func nextRecoveryURL(current: URL) -> URL {
        let currentKey = current.absoluteString
        if !masterVariantCandidates.isEmpty {
            failedVariantURLs.insert(currentKey)
            let candidates = masterVariantCandidates.filter { !failedVariantURLs.contains($0.absoluteString) }
            if !candidates.isEmpty {
                let index = recoveryVariantCursor % candidates.count
                recoveryVariantCursor += 1
                return candidates[index]
            }
            // All variants failed once: reset and keep cycling.
            failedVariantURLs.removeAll()
            let index = recoveryVariantCursor % masterVariantCandidates.count
            recoveryVariantCursor += 1
            return masterVariantCandidates[index]
        }
        return preferredRecoveryURL(from: current)
    }

    // MARK: - Playback session (Event Log)

    /// Opens this player's Event Log session on the first URL it plays, with
    /// the device and the player settings that matter when a stream fails.
    private func startPlaybackSessionIfNeeded(url: URL) {
        guard playbackSessionId == nil else { return }
        let id = UUID()
        playbackSessionId = id
        networkEventLogger.logPlayback(PlaybackSessionUpdate(
            sessionId: id,
            kind: .start(title: LogRedactor.pathAndQuery(of: url), host: NetworkEvent.hostLabel(for: url))
        ))
        recordPlayback(.event, "Device: \(DiagnosticsInfo.deviceModel), \(DiagnosticsInfo.osVersion), app \(DiagnosticsInfo.appVersion)")
        recordPlayback(.event, "Player: \(playerSettingsSummary())")
    }

    /// Lets the views around the player note what they did to it (why it
    /// was closed, app lifecycle, audio session changes), so a session log
    /// says whether the app or mpv ended playback.
    func recordAppEvent(_ text: String, level: PlaybackLogLevel = .event) {
        recordPlayback(level, text)
    }

    /// Adds a line to this player's session. Text is redacted first.
    private func recordPlayback(_ level: PlaybackLogLevel, _ text: String) {
        guard let id = playbackSessionId else { return }
        networkEventLogger.logPlayback(PlaybackSessionUpdate(
            sessionId: id,
            kind: .line(level, LogRedactor.redact(text))
        ))
    }

    private func endPlaybackSession(_ outcome: PlaybackSessionOutcome) {
        guard let id = playbackSessionId else { return }
        networkEventLogger.logPlayback(PlaybackSessionUpdate(sessionId: id, kind: .end(outcome)))
    }

    private var lastRecordedPause: Bool?

    /// True when `paused` differs from what was last written to the session.
    private func isPausedFlagChange(to paused: Bool) -> Bool {
        defer { lastRecordedPause = paused }
        return lastRecordedPause != paused
    }

    /// mpv lines worth keeping. "Set property:" echoes every option the app
    /// sets, including `http-header-fields` with the Authorization header.
    nonisolated static func belongsInPlaybackLog(_ text: String) -> Bool {
        !text.isEmpty
            && !text.hasPrefix("Set property:")
            && !text.localizedCaseInsensitiveContains("http-header-fields")
            && !text.localizedCaseInsensitiveContains("authorization:")
    }

    nonisolated static func endFileReasonName(_ reason: mpv_end_file_reason) -> String {
        switch reason {
        case MPV_END_FILE_REASON_EOF: return "end of file"
        case MPV_END_FILE_REASON_STOP: return "stopped"
        case MPV_END_FILE_REASON_QUIT: return "quit"
        case MPV_END_FILE_REASON_ERROR: return "error"
        case MPV_END_FILE_REASON_REDIRECT: return "redirect"
        default: return "reason \(reason.rawValue)"
        }
    }

    private func playerSettingsSummary() -> String {
        var parts = ["vo", "hwdec", "ao", "audio-channels", "deinterlace", "cache-secs"].map { name in
            "\(name)=\(stringProperty(name) ?? "?")"
        }
        if isRecordingInProgress { parts.append("recording in progress") }
        if preferKeyframeSeek { parts.append("catch-up") }
        return parts.joined(separator: ", ")
    }

    /// Container, duration and seekability once mpv has opened the stream.
    private func streamSummary() -> String {
        var parts: [String] = []
        if let format = stringProperty("file-format") { parts.append(format) }
        if let duration = stringProperty("duration"), let seconds = Double(duration), seconds > 0 {
            parts.append("duration \(Int(seconds))s")
        } else {
            parts.append("no duration")
        }
        if let seekable = stringProperty("seekable") { parts.append("seekable=\(seekable)") }
        if let tracks = stringProperty("track-list/count") { parts.append("\(tracks) track(s)") }
        return parts.joined(separator: ", ")
    }

    /// Size, pixel format and decoder of the video mpv now outputs.
    private func videoOutputSummary() -> String? {
        guard let width = stringProperty("video-params/w"),
              let height = stringProperty("video-params/h") else { return nil }
        var parts = ["\(width)x\(height)"]
        if let format = stringProperty("video-params/pixelformat") { parts.append(format) }
        if let gamma = stringProperty("video-params/gamma") { parts.append(gamma) }
        if let fps = stringProperty("container-fps"), let value = Double(fps), value > 0 {
            parts.append(String(format: "%.3g fps", value))
        }
        parts.append("hwdec=\(stringProperty("hwdec-current") ?? "no")")
        return parts.joined(separator: ", ")
    }

    private func shouldEmitMPVLog(level: String, text: String) -> Bool {
        let now = Date()
        let key = "\(level):\(text)"
        if lastPrintedMPVLog == key, now.timeIntervalSince(lastPrintedMPVLogAt) < 1 {
            return false
        }
        lastPrintedMPVLog = key
        lastPrintedMPVLogAt = now
        return true
    }

    private func preferredRecoveryURL(from current: URL) -> URL {
        if let primary = normalizedPrimaryMirrorURL(current), primary != current {
            return primary
        }
        if let sourceURL, sourceURL != current {
            return sourceURL
        }
        return current
    }

    private func normalizedPrimaryMirrorURL(_ url: URL) -> URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let rewritten = components.path
            .split(separator: "/")
            .map { segment -> String in
                let value = String(segment)
                if value.hasSuffix("-b"), value.count > 2 {
                    return String(value.dropLast(2))
                }
                return value
            }
            .joined(separator: "/")
        components.path = "/" + rewritten
        return components.url
    }
}
