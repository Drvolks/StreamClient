//
//  PlayerView+PictureInPicture.swift
//  nextpvr-apple-client
//
//  Picture in picture on iPhone and iPad
//

import MPVPixelBufferBridge
import SwiftUI

#if os(iOS)
extension PlayerView {
    func setupNativePiPIfNeeded() {
        let session = activePlayerSession
        guard session.pipController == nil, session.hasActiveSession else { return }
        session.setupPiP(
            playPauseHandler: { playing in
                if playing { session.player?.play() } else { session.player?.pause() }
            },
            isPausedQuery: { session.player?.isPaused ?? true }
        )
    }

    /// Leaves the player to the picture-in-picture window. `onEnd` does what
    /// `onDisappear` does on closing, for when the window is closed or
    /// something else is opened: no PlayerView is around by then, and what the
    /// app shows may already be the next playback's.
    func handOverToPictureInPicture() {
        // A skip still waiting to be applied: the place it leads to is part of
        // what is handed over.
        if let target = pendingLiveSeekTarget { seekLive(to: target) }
        activePlayerSession.continueWithoutView(
            PlayerViewState(
                startTimeOffset: startTimeOffset,
                catchupPlayedOffset: catchupPlayedOffset,
                catchupSessionId: runningCatchupSessionId,
                liveTracker: liveTracker
            ),
            onEnd: { [client, liveKeepalive, appState, playback, url, isLiveStream, positionSaver, runningCatchupSessionId] stoppedAt in
                BackgroundWork.run("End playback") {
                    if appState.nowPlaying?.id == playback {
                        appState.stopPlayback()
                    }
                    if isLiveStream {
                        liveKeepalive.stop(renewing: url)
                        await client.stopLiveStream(openedAt: url)
                    }
                    if let runningCatchupSessionId {
                        await client.endCatchupSession(runningCatchupSessionId)
                    }
                    if let stoppedAt {
                        await positionSaver.save(position: stoppedAt.position, duration: stoppedAt.duration)?.value
                    }
                    if case .recording = playback.content {
                        NotificationCenter.default.post(name: .recordingsDidChange, object: nil)
                    }
                }
            }
        )
    }

    func toggleNativePiP() {
        let session = activePlayerSession
        guard let controller = session.pipController else { return }

        if controller.isPictureInPictureActive {
            controller.stop()
            pipIsActive = false
            session.isPiPActive = false
        } else {
            session.isPiPActive = true
            // Not left to onDisappear alone: when the app goes to the
            // background right away, this view goes away only once it is back.
            handOverToPictureInPicture()
            controller.start()
            pipIsActive = true
            appState.dismissPlayer()
        }
    }
}
#endif
