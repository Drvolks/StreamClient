//
//  PlayerView+Controls.swift
//  nextpvr-apple-client
//
//  The controls over the video
//

import AVKit
import SwiftUI

extension PlayerView {
    var controlsOverlay: some View {
        VStack {
            topBar
            Spacer()
            centerControls
            Spacer()
            if isSeekable {
                seekBar
            } else if canSeekLive {
                liveSeekBar
            }
        }
        .background(
            LinearGradient(
                colors: [.black.opacity(0.7), .clear, .clear, .black.opacity(0.5)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    // MARK: - Top bar

    var closeButton: some View {
        Button { close() } label: {
            Image(systemName: "xmark")
                .font(.title2)
                .foregroundStyle(.white)
                .padding()
        }
        .buttonStyle(.plain)
    }

    private var topBar: some View {
        HStack {
            #if !os(tvOS)
            closeButton.accessibilityIdentifier("player-close-button")
            #endif

            Text(playing.title)
                .font(.headline)
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(0)

            Spacer()

            #if !os(tvOS)
            topButton(isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill") {
                isMuted.toggle()
                surface?.player?.setMuted(isMuted)
                scheduleHideControls()
            }
            .accessibilityIdentifier("player-mute-button")

            #if os(iOS)
            if AVPictureInPictureController.isPictureInPictureSupported() {
                topButton(pipIsActive ? "pip.exit" : "pip.enter", action: toggleNativePiP)
            }
            #endif

            if videoHeight != nil {
                topButton("gearshape.fill") {
                    if showSettingsPanel { dismissSettingsPanel() } else { openSettingsPanel() }
                }
            }
            #endif
        }
        .padding(.horizontal)
        .padding(.top, Theme.spacingMD)
    }

    #if !os(tvOS)
    private func topButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
                .padding(8)
        }
        .buttonStyle(.plain)
    }
    #endif

    // MARK: - Center

    private var centerControls: some View {
        HStack(spacing: 48) {
            if !isLiveStream || canSeekLive {
                controlButton("gobackward.\(seekBackwardTime)") {
                    if isLiveStream { seekLiveBy(-Double(seekBackwardTime)) } else { skip(-seekBackwardTime) }
                }
                .disabled(isLiveStream && displayLivePosition <= 0)
            }

            controlButton(isPlaying ? "pause.circle.fill" : "play.circle.fill", size: 64) {
                isPlaying.toggle()
            }

            if !isLiveStream || canSeekLive {
                controlButton("goforward.\(seekForwardTime)") {
                    if isLiveStream { seekLiveBy(Double(seekForwardTime)) } else { skip(seekForwardTime) }
                }
                // Nothing to skip into once we're at the live edge.
                .disabled(isLiveStream && isAtLiveEdge)
            }

            #if !os(tvOS)
            // Jump to the live edge or end of recording. Not offered on tvOS: the controls overlay is
            // display-only there (the mpv view keeps focus and drives everything
            // from remote presses), so the button can never be reached — up on the
            // remote opens the settings panel. The Siri Remote's skip-forward is
            // the live-edge path on tvOS instead; it clamps to the head.
            if canSeekLive {
                controlButton("forward.end.alt.fill", size: 28) { seekLive(to: liveBufferDuration) }
                    .disabled(isAtLiveEdge)
            } else if isRecordingInProgress && duration > 30 {
                controlButton("forward.end.alt.fill", size: 28) { seek(to: latestPosition) }
                    .disabled(currentPosition >= duration - 20)
            }
            #endif
        }
    }

    private func controlButton(_ icon: String, size: CGFloat = 40, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size))
                .foregroundStyle(.white)
                .padding(10)
                .playerControlGround()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Seek bars

    private var seekBar: some View {
        PlayerSeekBar(
            progress: displayedDuration > 0 ? displayedPosition / displayedDuration : 0,
            tint: .white,
            onDrag: { progress in
                seekPosition = playerPosition(forDisplayed: progress * displayedDuration)
                scheduleHideControls()
            },
            onSeek: { progress in
                seek(to: playerPosition(forDisplayed: progress * displayedDuration))
                seekPosition = nil
            },
            labels: {
                Text(displayedPosition.clockText)
                Spacer()
                Text(displayedDuration.clockText)
            }
        )
    }

    /// Timeshift bar: spans the whole server-side buffer, from where it started
    /// recording to the live edge, with the play position on it.
    private var liveSeekBar: some View {
        PlayerSeekBar(
            progress: liveBufferDuration > 0 ? displayLivePosition / liveBufferDuration : 0,
            tint: Theme.recording,
            onSeek: { seekLive(to: $0 * liveBufferDuration) },
            labels: {
                Text(displayLivePosition.clockText)
                Spacer()
                if isAtLiveEdge {
                    Label("LIVE", systemImage: "dot.radiowaves.left.and.right")
                        .foregroundStyle(Theme.recording)
                } else {
                    Text("-\(secondsBehindLive.clockText) behind live")
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Text(liveBufferDuration.clockText)
            }
        )
    }

    /// How far into the *programme* playback is, which after a catch-up
    /// continuation (#150) is ahead of the current stream's own timeline.
    /// Identical to the raw position while `catchupPlayedOffset` is 0.
    private var displayedPosition: Double {
        (seekPosition ?? currentPosition) - startTimeOffset + catchupPlayedOffset
    }

    /// Length of the programme as far as it has been fetched: what the current
    /// session holds, plus everything earlier sessions already played.
    private var displayedDuration: Double {
        duration + catchupPlayedOffset
    }

    /// Maps a point on the scrubber back onto the current stream's timeline.
    private func playerPosition(forDisplayed displayed: Double) -> Double {
        max(0, displayed - catchupPlayedOffset) + startTimeOffset
    }

    // MARK: - Seeking

    /// Just behind the end of a recording in progress.
    var latestPosition: Double { max(0, duration - 15) }

    func seek(to position: Double) {
        startCatchupSeekIndicatorIfNeeded()
        surface?.seekTo(position: position)
        currentPosition = position
    }

    func skip(_ seconds: Int) {
        startCatchupSeekIndicatorIfNeeded()
        surface?.seek(seconds: seconds)
    }

    // MARK: - Showing and hiding

    func toggleControls() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showControls.toggle()
            if !showControls { showSettingsPanel = false }
        }
        if showControls {
            #if os(macOS)
            NSCursor.setHiddenUntilMouseMoves(false)
            #endif
            scheduleHideControls()
        }
    }

    func scheduleHideControls() {
        guard !showSettingsPanel else { return }
        hideControlsTask?.cancel()
        hideControlsTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) { showControls = false }
            #if os(macOS)
            NSCursor.setHiddenUntilMouseMoves(true)
            #endif
        }
    }
}
