//
//  PlayerView+Catchup.swift
//  nextpvr-apple-client
//
//  Catch-up (#119): its sessions, which follow one another when the
//  programme is still airing (#150), and its slow seeks
//

import Foundation
import SwiftUI

extension PlayerView {
    /// The session feeding the player: after a continuation remint (#150) it is
    /// no longer the one this view was created with.
    var runningCatchupSessionId: String? {
        activeCatchupSessionId ?? playing.catchupSessionId
    }

    /// Best-effort revoke of a catch-up session, freeing the server-side slot
    /// immediately instead of waiting out the 10-minute idle TTL.
    func endCatchupSession(_ sessionId: String?) {
        guard let sessionId else { return }
        Task { [client] in await client.endCatchupSession(sessionId) }
    }

    /// Shows the "Seeking…" overlay for catch-up (#119) and arms a generous
    /// safety-net timeout that clears it even if mpv never reports
    /// restarted (e.g. the seek genuinely fails) — the overlay should never
    /// get permanently stuck up.
    func startCatchupSeekIndicatorIfNeeded() {
        guard playing.catchupSessionId != nil else { return }
        isCatchupSeeking = true
        catchupSeekSafetyTask?.cancel()
        catchupSeekSafetyTask = Task {
            try? await Task.sleep(for: .seconds(60))
            if !Task.isCancelled { isCatchupSeeking = false }
        }
    }

    func endCatchupSeekIndicator() {
        catchupSeekSafetyTask?.cancel()
        isCatchupSeeking = false
    }

    /// Whether this EOF is the archive edge of a catch-up session for a
    /// programme that is still airing — in which case a fresh session picks up
    /// where this one stopped instead of playback ending (#150).
    func continueCatchupIfNeeded() -> Bool {
        guard let program = playing.catchupProgram, playing.catchupSessionId != nil else { return false }
        // A single EOF surfaces twice (END_FILE plus the eof-reached property);
        // the second one must not mint a second session.
        guard !isContinuingCatchup else { return true }

        let playedThisSession = max(0, currentPosition - startTimeOffset)
        let isShort = CatchupContinuation.isShortSession(playedSeconds: playedThisSession)
        catchupShortSessionCount = isShort ? catchupShortSessionCount + 1 : 0
        guard !CatchupContinuation.shouldGiveUp(consecutiveShortSessions: catchupShortSessionCount) else {
            print("[Catchup] Ending playback: \(catchupShortSessionCount) continuations made no progress")
            return false
        }

        let played = catchupPlayedOffset + playedThisSession
        guard decision(for: program, played: played) != .finished else { return false }

        isContinuingCatchup = true
        startCatchupSeekIndicatorIfNeeded()
        catchupContinuationTask?.cancel()
        catchupContinuationTask = Task {
            await continueCatchup(playedSeconds: played, context: program)
        }
        return true
    }

    private func decision(for program: CatchupProgramContext, played: Double) -> CatchupContinuation.Decision {
        CatchupContinuation.decide(
            programStart: program.programStart, programEnd: program.programEnd, playedSeconds: played, now: Date()
        )
    }

    /// Mints the next session in the chain and reloads the player into it.
    /// `playedSeconds` is where playback got to, measured from the programme's
    /// scheduled start, which is exactly the `start` the new session needs.
    private func continueCatchup(playedSeconds: Double, context: CatchupProgramContext) async {
        defer { isContinuingCatchup = false }

        while !Task.isCancelled {
            switch decision(for: context, played: playedSeconds) {
            case .finished:
                return endCatchupPlayback()

            case .wait(let seconds):
                // Playback has drawn level with the broadcast; let a little more
                // of the programme air rather than mint a near-empty archive.
                try? await Task.sleep(for: .seconds(seconds))

            case .resume(let start):
                do {
                    let session = try await client.startCatchupSession(channelUuid: context.channelUuid, start: start)
                    guard !Task.isCancelled, let player = surface?.player else { return }

                    let previousSessionId = runningCatchupSessionId
                    activeCatchupSessionId = session.id
                    if appState.nowPlaying?.id == playback {
                        appState.nowPlaying?.catchupSessionId = session.id
                    }
                    // mpv restarts the new file at its own origin, so the part of
                    // the programme already played has to be carried separately —
                    // same shape as the live seek path's LivePositionTracker.
                    catchupPlayedOffset = playedSeconds
                    pendingCatchupRebase = true
                    startTimeOffset = 0
                    currentPosition = 0
                    duration = 0
                    player.loadURL(session.url)
                    isPlaying = true
                    print("[Catchup] Continuing at \(Int(playedSeconds))s into the programme")
                    endCatchupSession(previousSessionId)
                } catch {
                    print("[Catchup] Continuation failed: \(error.localizedDescription)")
                    endCatchupPlayback()
                }
                return
            }
        }
    }

    /// Ends playback the way `handlePlaybackEnded` would have, once the
    /// continuation chain decides there is nothing left to play.
    private func endCatchupPlayback() {
        endCatchupSeekIndicator()
        endPlayback("Close: catch-up programme finished")
    }
}
