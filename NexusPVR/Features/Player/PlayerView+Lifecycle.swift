//
//  PlayerView+Lifecycle.swift
//  PVR Client
//
//  The player view coming and going
//

import SwiftUI

extension PlayerView {
    func close(_ reason: String? = nil) {
        if let reason { logPlayerEvent(reason) }
        savePlaybackPosition()
        appState.stopPlayback()
    }

    func leave() {
        let session = activePlayerSession
        let departure = PlayerDeparture.resolve(
            playback: playback,
            shown: appState.isShowingPlayer ? appState.nowPlaying?.id : nil,
            running: session.playback,
            isOwner: session.owner == viewID,
            isPiPActive: session.isPiPActive
        )
        // Still "showing" means nothing in the app asked to close the
        // player: the system dismissed it, or the view was replaced.
        logPlayerEvent(appState.isShowingPlayer
            ? "Player view went away without a close request"
            : "Player view closed")
        #if os(tvOS)
        // What replaces this playback asks for its own mode.
        if departure == .closed { DisplayModeMatcher.shared.request(nil) }
        #endif
        // Save position BEFORE cleanup — cleanup destroys the MPV player
        // which can interfere with reading currentPosition.
        // Always save unconditionally — on tvOS the Menu button may be
        // intercepted by SwiftUI's fullScreenCover dismiss before reaching
        // the MPV view, so its menu command never comes.
        // Two exceptions: the view that took the player over saves from
        // here on, and starting the same thing over must not be undone.
        if departure != .takenOver, appState.nowPlaying?.id.startsOver(playback) != true {
            savePlaybackPosition()
        }
        switch departure {
        case .pictureInPicture:
            #if os(iOS)
            handOverToPictureInPicture()
            #endif
            // Don't stop player — mpv continues feeding PiP, so the server-side
            // stream and its keepalive have to stay up too. The keepalive is
            // owned by LiveStreamKeepalive precisely so it survives this view;
            // just stop routing buffer state into state that's about to die.
            liveKeepalive.detach()
        case .takenOver:
            break
        case .replaced, .closed:
            // After a replacement the app state is already the next
            // playback's, and so are the client's live stream and the
            // session: the calls below only reach what is this view's own.
            surface?.cleanup()
            surface = nil
            if departure == .closed, appState.isShowingPlayer {
                appState.stopPlayback()
            }
            endLiveStream()
            // The view's own session rather than `appState`'s, which
            // `appState.stopPlayback()` has already cleared.
            endCatchupSession(runningCatchupSessionId)
        }
        // Notify recordings list to refresh with updated progress.
        // Delay slightly so the async position save completes first.
        if playing.recordingId != nil {
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
            }
        }
        #if os(macOS)
        // Ensure cursor is visible when leaving the player
        NSCursor.setHiddenUntilMouseMoves(false)
        sleepBlocker.release()
        #else
        // Re-enable screen sleeping, unless another player has the screen
        if departure == .closed || departure == .pictureInPicture { sleepBlocker.release() }
        #endif
        for task in [qualityNoticeTask, catchupSeekSafetyTask, catchupContinuationTask] { task?.cancel() }
    }

    /// Goes on from where the previous view was when this one took over a
    /// running player (back from picture in picture). mpv is already in the
    /// right place, so the saved position must not be sought again, and the
    /// offsets worked out when the stream opened still hold.
    func pickUpRunningPlayback() {
        let session = activePlayerSession
        guard session.playback == playback, let state = session.viewState, let player = session.player else { return }
        startTimeOffset = state.startTimeOffset
        catchupPlayedOffset = state.catchupPlayedOffset
        liveTracker = state.liveTracker
        hasResumed = true
        isPlayerReady = true
        if let runningSessionId = state.catchupSessionId {
            activeCatchupSessionId = runningSessionId
            if appState.nowPlaying?.catchupSessionId != runningSessionId {
                // Opening the programme again minted a session the running
                // player has no use for.
                endCatchupSession(appState.nowPlaying?.catchupSessionId)
                appState.nowPlaying?.catchupSessionId = runningSessionId
            }
        } else {
            // Not for catch-up, where asking a busy mpv can block for seconds:
            // the position timer reports both within half a second.
            currentPosition = player.getTimePosition()
            duration = player.shownDuration
        }
    }
}
