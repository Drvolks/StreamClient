//
//  MPVPlayerCore+Position.swift
//  nextpvr-apple-client
//
//  Following the position, seeking, and recordings that are still growing
//

import Foundation

nonisolated extension MPVPlayerCore {
    func startPositionPolling() {
        positionTimer?.invalidate()
        positionTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard options.preferKeyframeSeek else { return poll() }
            guard pendingCatchupPolls < 4 else { return }
            pendingCatchupPolls += 1
            catchupPollQueue.async {
                self.poll()
                self.pendingCatchupPolls -= 1
            }
        }
    }

    private func poll() {
        let position = getTimePosition()
        let duration = options.isRecordingInProgress
            ? growingDuration(getDuration(), position: position) : getDuration()

        // Only query full video info every 2 seconds (4 ticks) to reduce mpv lock contention.
        // Position/duration are lightweight reads; getVideoInfo reads 6+ properties.
        pollCount += 1
        var info: MPVVideoInfo?
        if pollCount % 4 == 0 || lastVideoInfo?.codec == nil {
            info = getVideoInfo()
            if info != lastVideoInfo { logVideoInfo(info) }
            lastVideoInfo = info
        }

        Self.scheduleOnMain { [info] in
            self.callbacks.onPositionUpdate?(position, duration)
            if let info { self.callbacks.onVideoInfoUpdate?(info) }
        }
    }

    // MARK: - Seeking

    func seek(seconds: Int) {
        guard !options.preferKeyframeSeek else { return seekCatchup("seek \(seconds) relative+keyframes") }
        var delta = seconds
        if let end = recordingSeekLimit {
            let position = getTimePosition()
            if seconds > 0 {
                delta = min(seconds, Int(end - position))
                if delta <= 0 { return }
            } else {
                delta = max(seconds, Int(-position))
            }
        }
        command("seek \(delta) relative")
    }

    func seekTo(position: Double) {
        guard !options.preferKeyframeSeek else { return seekCatchup("seek \(position) absolute+keyframes") }
        command("seek \(min(position, recordingSeekLimit ?? position)) absolute")
    }

    /// Catch-up (#119): mpv_command_string("seek ...") was called directly
    /// on the main thread from the UI's seek button/drag handler. If
    /// mpv's core blocks reopening the demuxer against a slow/remote
    /// proxy, that call blocks too — freezing the whole app, not just
    /// playback (confirmed on-device: this, not the position-polling
    /// timer already fixed, is what an unrelated HTTP status-poll timer
    /// going silent in lockstep was actually catching). Nothing here
    /// needs the result synchronously, so route it off-main.
    private func seekCatchup(_ seek: String) {
        catchupPollQueue.async { [weak self] in _ = self?.command(seek) }
    }

    /// How far a recording in progress can be sought, nil for no limit. The
    /// smaller of mpv's available duration and the UI-reported duration (which
    /// already has the 15s safety margin applied) for raw TS streams. For HLS,
    /// all segments from the start are retained (-hls_list_size 0) and
    /// force-seekable is enabled, so seeking across the entire recorded duration
    /// is valid without being constrained by mpv's readahead cache.
    private var recordingSeekLimit: Double? {
        guard options.isRecordingInProgress else { return nil }
        let known = [reportedDuration, isHLS ? 0 : getDuration()].filter { $0 > 0 }
        return known.min()
    }

    // MARK: - Recording in progress

    /// Estimates the growing duration via HLS playlist, start time, or HEAD,
    /// then subtracts a 15s safety margin so the seek bar and playback never
    /// reach the actual write edge (same approach as Kodi's NextPVR addon). The
    /// demuxer still has real data beyond this point, preventing EOF stalls
    /// during normal playback.
    private func growingDuration(_ duration: Double, position: Double) -> Double {
        recordingMonitor.updateBaseline(duration: duration)
        recordingMonitor.refreshIfNeeded()
        let elapsed = options.recordingStartTime.map { Date().timeIntervalSince($0) } ?? 0
        let knownEnd = max(duration, recordingMonitor.estimatedDuration, elapsed)
        reportedDuration = max(0, knownEnd - 15)
        checkRecordingStalled(position: position, knownEnd: knownEnd)
        return reportedDuration
    }

    /// Detects playback parked at the write edge of a growing recording — which
    /// the demuxer's EOF retry loop will never resolve on its own — and reopens
    /// the stream far enough behind the edge to have decodable content.
    /// See `StalledRecordingRecovery` for the rules.
    private func checkRecordingStalled(position: Double, knownEnd: Double) {
        let now = Date()
        if position > lastAdvancingPosition + 0.5 {
            lastAdvancingPosition = position
            positionStalledSince = now
            return
        }
        // A user pause is not a stall (mpv's `pause` is the user's; rebuffering
        // shows up as paused-for-cache, which is exactly what we want to catch),
        // and the first tick after a load starts the clock rather than counting
        // the gap since .distantPast as an eternity-long stall.
        guard !isPaused, positionStalledSince > .distantPast else {
            positionStalledSince = now
            return
        }

        guard let url = recordingMonitor.currentURL, StalledRecordingRecovery.shouldReload(
            position: position,
            knownEnd: knownEnd,
            stalledFor: now.timeIntervalSince(positionStalledSince),
            sinceLastReload: now.timeIntervalSince(lastStallReloadAt),
            lastReloadTarget: lastStallReloadTarget
        ) else { return }

        let target = StalledRecordingRecovery.reloadTarget(position: position, knownEnd: knownEnd)
        lastStallReloadAt = now
        lastStallReloadTarget = target
        let start = String(format: "%.1f", target)
        guard command("loadfile \"\(url.absoluteString)\" replace -1 start=\(start)") == nil else { return }
        print("MPV: recording stalled at \(position)s (edge \(knownEnd)s) — reopening at \(start)s")
        // The reopened file re-probes its duration, so the size/duration anchor
        // the estimate extrapolates from has to be taken again.
        recordingMonitor.resetBaseline()
        positionStalledSince = .distantPast
        lastAdvancingPosition = 0
    }
}
