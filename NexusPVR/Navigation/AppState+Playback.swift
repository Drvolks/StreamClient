//
//  AppState+Playback.swift
//  nextpvr-apple-client
//
//  Starting and stopping playback
//

import Foundation

extension AppState {
    /// Runs stream-URL resolution behind the "starting stream" indicator. Clears
    /// the indicator however the work ends, so a thrown error can't leave it stuck.
    func preparingStream<T>(_ work: () async throws -> T) async rethrows -> T {
        isPreparingStream = true
        defer { isPreparingStream = false }
        return try await work()
    }

    /// Shows the player on `url`. What was playing ends, unless it is the same
    /// thing (`PlaybackID`): that one goes on where it is, back from picture in
    /// picture if it was there. `fromBeginning` starts it over instead.
    func playStream(
        url: URL,
        title: String,
        downloadId: UUID? = nil,
        recordingId: Int? = nil,
        resumePosition: Int? = nil,
        channelId: Int? = nil,
        channelName: String? = nil,
        isRecordingInProgress: Bool = false,
        recordingStartTime: Date? = nil,
        catchupSessionId: String? = nil,
        catchupProgram: CatchupProgramContext? = nil,
        catchupGuideReturnTime: Date? = nil,
        vodId: String? = nil,
        fromBeginning: Bool = false
    ) {
        #if DEBUG
        let effectiveURL: URL
        if UserDefaults.standard.bool(forKey: "debugStreamEnabled"),
           let debugURL = UserDefaults.standard.string(forKey: "debugStreamURL"),
           let override = URL(string: debugURL) {
            effectiveURL = override
            print("DEBUG: stream URL overridden to \(debugURL)")
        } else {
            effectiveURL = url
        }
        #else
        let effectiveURL = url
        #endif
        if fromBeginning { playbackRestarts += 1 }
        let content = PlaybackContent(
            downloadId: downloadId, vodId: vodId, recordingId: recordingId, catchupProgram: catchupProgram, channelId: channelId
        )
        nowPlaying = NowPlaying(
            id: PlaybackID(content, openedAt: effectiveURL, restarts: playbackRestarts),
            url: effectiveURL,
            // Callers pass raw EPG titles; drop the ᴺᵉʷ / ᴸᶦᵛᵉ markers for display.
            title: EPGTitleMarkers.clean(title),
            downloadId: downloadId,
            recordingId: recordingId,
            resumePosition: resumePosition,
            channelId: channelId,
            channelName: channelName,
            isRecordingInProgress: isRecordingInProgress,
            recordingStartTime: recordingStartTime,
            catchupSessionId: catchupSessionId,
            catchupProgram: catchupProgram,
            vodId: vodId
        )
        self.catchupGuideReturnTime = catchupGuideReturnTime
        isPreparingStream = false
        isShowingPlayer = true
    }

    func playStream(url: URL, title: String, channelId: Int, channelName: String) {
        var history = WatchHistory.load()
        history.recordChannelPlay(channelId: channelId, channelName: channelName)
        history.save()
        playStream(url: url, title: title, recordingId: nil, channelId: channelId, channelName: channelName)
    }

    func stopPlayback() {
        isShowingPlayer = false
        nowPlaying = nil
    }

    /// Clears the pending target only after the reconstructed macOS guide has
    /// had time to install its scroll anchors and restore the horizontal
    /// position. The match prevents an old restoration task from clearing a
    /// newer playback target.
    func clearCatchupGuideReturnTime(ifMatching returnTime: Date) {
        guard catchupGuideReturnTime == returnTime else { return }
        catchupGuideReturnTime = nil
    }

    /// Dismiss the player UI without clearing playback state (used for PiP).
    func dismissPlayer() {
        isShowingPlayer = false
    }
}
