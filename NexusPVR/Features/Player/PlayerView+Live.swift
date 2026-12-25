//
//  PlayerView+Live.swift
//  nextpvr-apple-client
//
//  Live TV: keeping the stream open on the server and moving inside its
//  timeshift buffer
//

import Foundation
import SwiftUI

extension PlayerView {
    /// Attaches this view to the server-side live stream renewal loop.
    ///
    /// NextPVR reclaims the tuner and deletes the timeshift buffer after 15
    /// seconds without a renewal. While playing, mpv's socket reads mask this;
    /// once paused, mpv fills its demuxer cache and stops reading, so without
    /// renewals the stream is torn down mid-pause and resume plays only the
    /// local cache before dying (issue #120).
    ///
    /// The loop itself lives in `LiveStreamKeepalive`, not in this view's state:
    /// entering native PiP destroys `PlayerView` while playback continues, so a
    /// view-owned task would leak and the view rebuilt on restore would start a
    /// second one (issue #133). Starting for a URL that's already being renewed
    /// adopts the running loop instead.
    func startLiveKeepalive() {
        // Only a genuinely new stream resets the timeshift view state — adopting the
        // loop after a PiP restore has to keep what it already knows about the buffer.
        if !isLiveStream || !liveKeepalive.isRunning(for: url) {
            liveStreamInfo = nil
            liveStreamInfoAt = .distantPast
            liveTracker = LivePositionTracker()
        }
        guard isLiveStream else { return liveKeepalive.stop() }
        liveKeepalive.start(
            streamKey: url,
            renew: { [client] in try? await client.renewLiveStream() },
            onInfo: { info, at in
                liveStreamInfo = info
                liveStreamInfoAt = at
            }
        )
    }

    /// Stops renewing and releases the server-side stream so the tuner is freed
    /// right away instead of after the renewal timeout. Not called while PiP is
    /// still playing.
    func endLiveStream() {
        cancelPendingLiveSeek()
        guard isLiveStream else { return }
        liveKeepalive.stop(renewing: url)
        Task { [client, url] in await client.stopLiveStream(openedAt: url) }
    }

    // MARK: - Timeshift buffer

    /// Length of the server-side buffer, extrapolated from the last poll — it grows
    /// in real time, so waiting for the next 10s `stream.info` would make the live
    /// edge visibly stutter.
    var liveBufferDuration: Double {
        guard let liveStreamInfo, liveStreamInfoAt > .distantPast else { return 0 }
        return liveStreamInfo.streamDuration + Date().timeIntervalSince(liveStreamInfoAt)
    }

    /// Play position measured from the start of the buffer, not from the start of
    /// the current stream — those differ once a seek has reopened at an offset,
    /// and mpv's own origin can move mid-stream (#148). While skip presses are
    /// still being coalesced, where they lead.
    var displayLivePosition: Double {
        pendingLiveSeekTarget ?? liveTracker.position
    }

    var secondsBehindLive: Double {
        max(0, liveBufferDuration - displayLivePosition)
    }

    var isAtLiveEdge: Bool { secondsBehindLive <= LiveTimeshift.edgeMargin }

    /// Live seeking needs a buffer with a usable byte-rate ratio, a way to reload,
    /// and enough content to be worth offering.
    var canSeekLive: Bool {
        isLiveStream
            && liveStreamInfo?.bytesPerSecond != nil
            && surface != nil
            && liveBufferDuration > LiveTimeshift.minimumBuffer
    }

    private func cancelPendingLiveSeek() {
        liveSeekCommitTask?.cancel()
        liveSeekCommitTask = nil
        pendingLiveSeekTarget = nil
    }

    /// Reopens the stream at `position` (seconds from buffer start). NextPVR can't
    /// seek an open `/live` response, so this is a reload rather than an mpv seek.
    func seekLive(to position: Double) {
        guard canSeekLive else { return }
        cancelPendingLiveSeek()

        let target = LiveTimeshift.clampedTarget(position, bufferDuration: liveBufferDuration)
        guard let offset = liveStreamInfo?.byteOffset(forPosition: target),
              let url = client.liveStreamSeekURL(byteOffset: offset) else { return }

        // mpv restarts at 0 in the reopened stream, so the buffer position it maps
        // to has to be carried separately.
        liveTracker.anchor(at: target)
        currentPosition = 0
        lastLiveSeekAt = Date()
        surface?.player?.loadURL(url)
        isPlaying = true
        scheduleHideControls()
    }

    /// Coalesces rapid skip presses into a single reload. Every live seek reopens
    /// the stream server-side, and tvOS hold-to-scrub fires every 250ms, so applying
    /// them one for one would thrash the tuner. The pending target drives the
    /// timeshift bar in the meantime, so each press still shows up immediately.
    func seekLiveBy(_ delta: Double) {
        guard canSeekLive else { return }
        let target = LiveTimeshift.clampedTarget(displayLivePosition + delta, bufferDuration: liveBufferDuration)
        // Already there — skip-forward at the live edge shouldn't churn the tuner.
        // (tvOS drives this from remote presses, which have no disabled state.)
        guard abs(target - displayLivePosition) >= 1 else { return }
        pendingLiveSeekTarget = target
        liveSeekCommitTask?.cancel()
        liveSeekCommitTask = Task {
            try? await Task.sleep(for: LiveTimeshift.seekCommitDelay)
            guard !Task.isCancelled, let target = pendingLiveSeekTarget else { return }
            seekLive(to: target)
        }
    }

    /// Handles the EOF that a live reload can hit when it reopens at a byte offset
    /// the server hasn't flushed yet: mpv reads zero bytes and reports end-of-file,
    /// which would otherwise tear the player down and drop the user back to the
    /// guide. NextPVR's `/live` is raw MPEG-TS, so the HLS recovery path in
    /// `MPVPlayerCore` doesn't cover it.
    ///
    /// Retries a little further back each time — the previous offset already proved
    /// it wasn't readable — and gives up after a few attempts so a genuinely dead
    /// stream still ends.
    ///
    /// Returns true when the EOF was absorbed and the caller should not tear down.
    func recoverFromLiveEdgeEOF() -> Bool {
        guard canSeekLive, LiveTimeshift.shouldRetryAfterEOF(
            secondsSinceLastSeek: Date().timeIntervalSince(lastLiveSeekAt),
            retryCount: liveEdgeRetryCount
        ) else { return false }

        liveEdgeRetryCount += 1
        seekLive(to: LiveTimeshift.retryTarget(from: liveTracker.position, attempt: liveEdgeRetryCount))
        return true
    }
}
