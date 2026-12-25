//
//  MPVPlayerCore.swift
//  nextpvr-apple-client
//
//  The mpv player behind every platform's player surface
//

import Foundation
import Libmpv
import SwiftUI
import os

nonisolated class MPVPlayerCore: NSObject, @unchecked Sendable {
    /// Helper to schedule work safely onto the main dispatch queue from any thread (including mpv render callbacks).
    /// Uses DispatchQueue.main.async to satisfy queue-assertion APIs that crash on non-main-queue invocation.
    static func scheduleOnMain(_ closure: @MainActor @escaping () -> Void) {
        DispatchQueue.main.async {
            closure()
        }
    }

    var mpv: OpaquePointer?
    var options = MPVPlayerOptions()
    var callbacks = MPVPlayerCallbacks()
    /// Where playback errors are shown. Changes with the player view when one
    /// takes a running player over; main thread only.
    var errorBinding: Binding<String?>?
    private(set) var isDestroyed = false
    let eventLoopGroup = DispatchGroup()

    var positionTimer: Timer?
    var pollCount = 0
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
    let catchupPollQueue = DispatchQueue(label: "MPVPlayerCore.catchupPoll")
    /// Caps how many catch-up polls can be queued during a stall (~2s of
    /// backlog at the 0.5s tick rate) so a very long stall doesn't pile up
    /// unboundedly. Read/written from both the main thread (Timer tick) and
    /// `catchupPollQueue` (completion) — an informal race like the rest of
    /// this `@unchecked Sendable` class's polling state; worst case is an
    /// off-by-one on the cap, never a crash.
    var pendingCatchupPolls = 0
    var lastVideoInfo: MPVVideoInfo?
    var hasLoggedVideoInfo = false

    let recordingMonitor = MPVRecordingMonitor()
    /// The last duration reported to the player view for a recording in
    /// progress (with 15s margin already applied).
    var reportedDuration: Double = 0
    // Stalled in-progress recording recovery (#127)
    var lastAdvancingPosition: Double = 0
    var positionStalledSince: Date = .distantPast
    var lastStallReloadAt: Date = .distantPast
    var lastStallReloadTarget: Double?

    private(set) var currentURL: URL?
    private(set) var sourceURL: URL?
    private var streamHeaders: [String: String] = [:]
    var lastPlaybackError: String?
    var isChangingTrack = false
    var hasTriedHwdecCopy = false
    var hasDisabledHwdecForSession = false
    // Live HLS recovery
    var hasAppliedLiveHLSProfile = false
    var hasTriedMasterPlaylistFallback = false
    var masterVariantCandidates: [URL] = []
    var failedVariantURLs: Set<String> = []
    var recoveryVariantCursor = 0
    var lastLiveHLSReloadAt: Date = .distantPast

    let networkEventLogger: any NetworkEventLogging
    /// The Event Log playback session for this player, started by the first
    /// `loadURL` and ended by `destroy()`. Written on the main thread before
    /// mpv is asked to open anything, read from the event loop afterwards.
    var playbackSessionId: UUID?
    /// The audio output last written to the event log, e.g. "avfoundation
    /// (5.1)". Only touched on the event loop.
    var lastAudioOutput: String?
    /// Last "paused-for-cache" value written to the session, to log changes only.
    var lastPausedForCache = false
    private var lastRecordedPause: Bool?
    var lastPrintedMPVLog: String?
    var lastPrintedMPVLogAt: Date = .distantPast

    /// Counted on the event loop, read by `videoStats()`.
    let streamHealth = OSAllocatedUnfairLock(initialState: StreamHealth())
    /// Where `videoStats()` reads mpv. Never on the main thread: a reading can
    /// wait for mpv's core, and the display layer gets its frames there.
    let videoStatsQueue = DispatchQueue(label: "MPVPlayerCore.videoStats", qos: .utility)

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

        positionTimer?.invalidate()
        positionTimer = nil

        // Break reference cycles with SwiftUI @State
        callbacks = MPVPlayerCallbacks()
        recordingMonitor.stop()

        // Tell mpv to quit gracefully — this shuts down the VO thread, audio, etc.
        command("quit")

        // Wait for the event loop thread to finish (it exits on MPV_EVENT_SHUTDOWN)
        eventLoopGroup.wait()

        if let mpv {
            mpv_terminate_destroy(mpv)
            self.mpv = nil
        }
    }

    func getTimePosition() -> Double { double("time-pos") ?? 0 }

    func getDuration() -> Double { double("duration") ?? 0 }

    /// The duration as the position timer reports it to the player view.
    var shownDuration: Double {
        options.isRecordingInProgress ? reportedDuration : getDuration()
    }

    // MARK: - Opening a stream

    func loadURL(_ url: URL) {
        loadURL(url, isFallbackAttempt: false)
    }

    func setStreamHeaders(_ headers: [String: String]) {
        streamHeaders = headers
        applyHTTPHeaders()
    }

    private func applyHTTPHeaders() {
        set("http-header-fields", streamHeaders.map { "\($0.key): \($0.value)" }.joined(separator: ","))
    }

    func loadURL(_ url: URL, isFallbackAttempt: Bool) {
        guard mpv != nil else {
            print("MPV: No context available")
            return
        }
        currentURL = url
        if !isFallbackAttempt {
            sourceURL = url
            hasTriedMasterPlaylistFallback = false
            masterVariantCandidates = []
            failedVariantURLs.removeAll()
            recoveryVariantCursor = 0
        }
        if isLiveHLS { applyLiveHLSProfileIfNeeded() }
        applyHTTPHeaders()
        print("MPV: Loading URL: \(url.absoluteString)")
        startPlaybackSessionIfNeeded(url: url)
        recordPlayback(.event, "Loading \(LogRedactor.redact(url: url))\(isFallbackAttempt ? " (fallback)" : "")")

        if options.isRecordingInProgress && isHLS {
            set("demuxer-lavf-o", "live_start_index=0")
            set("stream-lavf-o", "reconnect=1,reconnect_streamed=1,reconnect_delay_max=3")
            // HLS playlists are marked non-seekable by the demuxer; enable
            // seeking within the available segment window.
            set("force-seekable", "yes")
        } else {
            // .ts or any non-HLS in-progress stream (e.g. NextPVR's extensionless
            // /live?recording=X endpoint serves MPEG-TS). Treat as growing file.
            let isTS = url.pathExtension.lowercased() == "ts" || options.isRecordingInProgress
            set("demuxer-lavf-o", isTS ? "fflags=+genpts+igndts" : "")
            set("force-seekable", "no")
        }

        if let error = command("loadfile \"\(url.absoluteString)\" replace") {
            recordPlayback(.error, "loadfile failed: \(error)")
        }
    }

    func startRecordingMonitor(url: URL) {
        guard mpv != nil else { return }
        recordingMonitor.start(url: url, startTime: options.recordingStartTime, headers: streamHeaders)
    }

    // MARK: - Playing

    func play() { setPaused(false) }
    func pause() { setPaused(true) }
    var isPaused: Bool { flag("pause") ?? true }

    private func setPaused(_ paused: Bool) {
        // Written to the session when it differs from what was last written.
        guard mpv != nil, set("pause", paused ? "yes" : "no"), lastRecordedPause != paused else { return }
        lastRecordedPause = paused
        recordPlayback(.event, paused ? "Paused" : "Resumed")
    }

    func setMuted(_ muted: Bool) { set("mute", muted ? "yes" : "no") }
    var isMuted: Bool { flag("mute") ?? false }

    func setAudioTrack(_ trackId: Int) {
        guard mpv != nil else { return }
        isChangingTrack = true
        set("aid", "\(trackId)")
        // Allow enough time for mpv to reconfigure audio on non-seekable streams
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            self?.isChangingTrack = false
        }
    }

    func setSubtitleTrack(_ trackId: Int?) {
        set("sid", trackId.map(String.init) ?? "no")
    }
}
