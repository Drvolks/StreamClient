//
//  PlayerView+Playback.swift
//  PVR Client
//
//  Resuming, ending and saving what plays
//

import Foundation

extension PlayerView {
    func durationChanged() {
        guard duration > 0 else { return }
        // A continuation stream (#150) carries its own PTS base, so the
        // display offset has to be recaptured the way the first load does.
        if pendingCatchupRebase {
            pendingCatchupRebase = false
            startTimeOffset = currentPosition > 1 ? currentPosition : 0
        }
        // Resume playback position once duration is known (playback has started)
        guard !hasResumed else { return }
        hasResumed = true
        // Capture initial position as display offset for streams with non-zero
        // start times (e.g., in-progress recordings with PTS offset)
        if currentPosition > 1 {
            startTimeOffset = currentPosition
        }
        guard let resumePosition = playing.resumePosition, resumePosition > 0 else {
            isPlayerReady = true
            return
        }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            surface?.seekTo(position: Double(resumePosition))
            // Show player after seek completes
            try? await Task.sleep(for: .milliseconds(500))
            isPlayerReady = true
        }
    }

    /// Playback reached the end of the file mpv is reading. That means the
    /// stream ended for a recording, but for live TV and for catch-up on a
    /// programme that is still airing it only means the readable edge moved
    /// ahead of us — both get a chance to recover before playback ends.
    func handlePlaybackEnded() {
        if recoverFromLiveEdgeEOF() || continueCatchupIfNeeded() { return }
        endPlayback("Close: playback ended")
    }

    func endPlayback(_ reason: String) {
        logPlayerEvent(reason)
        savePlaybackPosition()
        positionSaver.markAsWatched(position: currentPosition, duration: duration)
        if !isRecordingInProgress { appState.stopPlayback() }
    }

    /// Writes to this player's playback session in the Event Log.
    func logPlayerEvent(_ text: String) {
        guard activePlayerSession.playback == playback else { return }
        activePlayerSession.player?.recordAppEvent(text)
    }

    /// No app-level reload is needed for a stall: stream-lavf-growing-file
    /// closes and reopens the file at the stream layer.
    func detectBuffering() {
        stallDetector.update(position: isRecordingInProgress && isPlayerReady && isPlaying ? currentPosition : nil)
    }

    var positionSaver: PlaybackPositionSaver {
        PlaybackPositionSaver(
            content: playback.content,
            isRecordingInProgress: isRecordingInProgress,
            setRecordingPosition: { [client] recordingId, seconds in
                try? await client.setRecordingPosition(recordingId: recordingId, positionSeconds: seconds)
            }
        )
    }

    func savePlaybackPosition() {
        positionSaver.save(position: currentPosition, duration: duration)
    }

    /// Polls the subtitle text while playing & periodically autosaves the position.
    func followSubtitles() async {
        // Wait for tracks to be populated after demuxing starts
        try? await Task.sleep(for: .seconds(2))
        autoSelectSubtitleIfNeeded()

        var tick = 0
        while !Task.isCancelled {
            let text = surface?.player?.getSubtitleText()
            if text != currentSubtitleText {
                currentSubtitleText = text
            }
            tick += 1
            // Every 60 * 250ms = 15 seconds
            if tick % 60 == 0, isPlaying && currentPosition > 10 { savePlaybackPosition() }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }
}
