//
//  PlayerView.swift
//  nextpvr-apple-client
//
//  Video player view using MPV for MPEG-TS support
//

import AVFoundation
import SwiftUI

struct PlayerView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var client: PVRClient
    @Environment(\.scenePhase) private var scenePhase

    /// What this view plays. The view presenting it uses its id as `.id`, so
    /// opening something else builds another `PlayerView`.
    let playing: NowPlaying

    // Injected dependencies (default to app singletons via Dependencies)
    var activePlayerSession: any ActivePlayerSessionManaging = Dependencies.activePlayerSession
    var networkEventLogger: any NetworkEventLogging = Dependencies.networkEventLogger
    var liveKeepalive: LiveStreamKeepalive = Dependencies.liveStreamKeepalive

    /// Tells this view from another one on the same playback — see
    /// `ActivePlayerSession.owner`.
    @State var viewID = UUID()
    /// Where mpv draws, once SwiftUI has built it.
    @State var surface: (any MPVPlayerSurface)?
    @State var isPlaying = true
    @State private var errorMessage: String?
    @State var currentPosition: Double = 0
    @State var duration: Double = 0
    @State var startTimeOffset: Double = 0
    @State var hasResumed = false
    @State var isPlayerReady = false
    @State var sleepBlocker = PlayerSleepBlocker()

    // Controls
    @State var showControls = true
    @State var hideControlsTask: Task<Void, Never>?
    @State var seekPosition: Double?
    @State var seekBackwardTime = UserPreferences.load().seekBackwardSeconds
    @State var seekForwardTime = UserPreferences.load().seekForwardSeconds
    @State var isMuted = false
    @State var pipIsActive = false
    /// Copy of the client's stream-quality fallback notice, held locally so it
    /// can be dismissed and auto-hidden without clearing the client's state
    /// before the banner has been seen.
    @State var qualityNotice: String?
    @State var qualityNoticeTask: Task<Void, Never>?

    // Settings panel
    @State var showSettingsPanel = false
    @State var settingsTab: StreamSettingsTab = .video
    @State var trackList: [MPVTrack] = []
    @State var videoHeight: Int?
    @State var audioChannelLayout: String?
    @State var currentSubtitleText: String?
    /// What the Siri Remote is on: -1 = the tabs, 0+ = a row.
    @State var focusedPanelRow = -1
    @State var dispatchProfileBadge: String?

    // Live timeshift
    /// Latest server-side buffer state, plus when it arrived so the live edge can be
    /// extrapolated between polls (the buffer grows in real time).
    @State var liveStreamInfo: LiveStreamInfo?
    @State var liveStreamInfoAt: Date = .distantPast
    /// Where playback sits inside the server-side buffer. Integrated from mpv's
    /// position rather than read off it, since mpv's origin shifts under us —
    /// see `LivePositionTracker` (#148).
    @State var liveTracker = LivePositionTracker()
    /// Target of skip presses not yet committed to a reload — see `seekLiveBy`.
    @State var pendingLiveSeekTarget: Double?
    @State var liveSeekCommitTask: Task<Void, Never>?
    /// When the last live reload was issued, and how many times we've retried it
    /// after an immediate EOF — see `recoverFromLiveEdgeEOF()`.
    @State var lastLiveSeekAt: Date = .distantPast
    @State var liveEdgeRetryCount = 0

    // Recording in progress
    @State var stallDetector = StallDetector()

    // Catch-up
    /// True from the moment a catch-up (#119) seek is triggered until mpv
    /// reports playback restarted. Catch-up seeks land on an unindexed,
    /// variable-bitrate remote stream — mpv has to do dozens of real
    /// network round-trips to locate the byte position, so this can take
    /// tens of seconds (confirmed via mpv's own verbose log, independent of
    /// the app). This just makes that wait read as "seeking" instead of a
    /// frozen player. Unrelated to `stallDetector`, which only
    /// watches recordings in progress.
    @State var isCatchupSeeking = false
    @State var catchupSeekSafetyTask: Task<Void, Never>?
    /// Seconds of the programme played by *earlier* catch-up sessions in this
    /// continuation chain (#150). Stays 0 until the first remint, so every
    /// display and seek expression is unchanged for a single-session playback.
    @State var catchupPlayedOffset: Double = 0
    /// The session currently feeding the player. Diverges from
    /// `catchupSessionId` after the first continuation remint.
    @State var activeCatchupSessionId: String?
    @State var catchupContinuationTask: Task<Void, Never>?
    @State var isContinuingCatchup = false
    @State var catchupShortSessionCount = 0
    /// Set across a continuation reload: the replacement stream has its own PTS
    /// base, so `startTimeOffset` has to be recaptured from it.
    @State var pendingCatchupRebase = false

    var playback: PlaybackID { playing.id }
    var url: URL { playing.url }
    var isRecordingInProgress: Bool { playing.isRecordingInProgress }

    /// Catch-up playback (#119) is a discrete, fully-buffered show, not a
    /// live tuner feed — excluding it here routes it to the same
    /// duration/scrubber controls as a recording (`isSeekable`) instead of the
    /// live-edge timeshift bar, and skips the live keepalive/EOF-recovery
    /// machinery that's meaningless for it.
    ///
    /// A local file is never live either. An offline download carries neither a
    /// recording id nor a catch-up session, so without this it would land on
    /// the live-edge bar and refuse to seek.
    ///
    /// VOD (#17) is a finished file served through the proxy: seekable, with
    /// no tuner to keep alive.
    var isLiveStream: Bool {
        playing.recordingId == nil && playing.catchupSessionId == nil && playing.vodId == nil && !url.isFileURL
    }

    /// Whether the player itself can go anywhere in what it plays.
    var isSeekable: Bool { !isLiveStream && duration > 0 }

    // MARK: - Body

    var body: some View {
        ZStack {
            video

            // Loading overlay - hide video until ready (prevents seeing start before resume)
            if !isPlayerReady { loadingOverlay }

            // Buffering overlay for in-progress recordings
            if stallDetector.isStalled && isRecordingInProgress && isPlayerReady {
                PlayerBusyNotice(text: "Buffering...")
            }

            if isCatchupSeeking && isPlayerReady {
                PlayerBusyNotice(text: "Seeking…")
                    // Declared above controlsOverlay in the ZStack, so without an
                    // explicit zIndex it rendered behind the center pause button
                    // (equal default zIndex falls back to declaration order).
                    .zIndex(1)
            }

            if let currentSubtitleText, isPlayerReady {
                PlayerSubtitleOverlay(
                    text: currentSubtitleText, bottomInset: showControls && (isSeekable || canSeekLive) ? 80 : 20
                )
            }

            if showControls && isPlayerReady {
                controlsOverlay
            }

            if showSettingsPanel && isPlayerReady {
                streamSettingsPanel
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            }

            if let errorMessage { errorOverlay(errorMessage) }
            if let qualityNotice { qualityOverlay(qualityNotice) }

            #if os(macOS)
            keyboardShortcuts
            #endif
        }
        .background(Color.black)
        .accessibilityIdentifier("player-view")
        #if os(tvOS)
        .onExitCommand {
            if showSettingsPanel {
                dismissSettingsPanel()
            } else {
                close("Close requested: Menu/Back (exit command)")
            }
        }
        .onChange(of: showSettingsPanel) {
            appState.tvosPlayerSettingsPanelOpen = showSettingsPanel
            if !showSettingsPanel {
                scheduleHideControls()  // always re-arm auto-hide when the panel closes
            }
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            logPlayerEvent("App is now \(phase)")
        }
        #if !os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            logPlayerEvent(PlayerDiagnostics.describeInterruption(note))
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { note in
            logPlayerEvent(PlayerDiagnostics.describeRouteChange(note))
        }
        #endif
        .onAppear {
            adoptQualityNotice()
            scheduleHideControls()
            sleepBlocker.update(isLiveStream: isLiveStream, isPlaying: isPlaying)
            startLiveKeepalive()
            pickUpRunningPlayback()
        }
        .onDisappear(perform: leave)
        #if DISPATCHERPVR
        .task(id: appState.nowPlaying?.channelName) { await followDispatchProfile() }
        #endif
        .onChange(of: duration) {
            durationChanged()
            // duration keeps growing for in-progress recordings even when
            // position is frozen by cache-pause, so this fires the detection
            // when onChange(of: currentPosition) can't.
            detectBuffering()
        }
        .onChange(of: currentPosition) { _, position in
            // Playback got going again, so the previous live reload landed on
            // readable data — start the retry budget over for the next seek.
            if liveEdgeRetryCount > 0 && position > 2 {
                liveEdgeRetryCount = 0
            }
            if isLiveStream {
                liveTracker.update(playerPosition: position)
            }
            detectBuffering()
        }
        .onChange(of: isPlaying) {
            if !isPlaying { savePlaybackPosition() }
            // Pausing live TV still has to hold the system awake — see
            // PlayerPowerAssertion.
            sleepBlocker.update(isLiveStream: isLiveStream, isPlaying: isPlaying)
        }
        // Reopening the channel already on screen keeps this view. A notice
        // about another channel is left to the view that will show it.
        .onChange(of: appState.isPreparingStream) { _, isPreparing in
            if !isPreparing, appState.nowPlaying?.id == playback { adoptQualityNotice() }
        }
        .task(id: isPlayerReady) {
            if isPlayerReady { await followSubtitles() }
        }
    }

    private var video: some View {
        MPVContainerView(
            playback: playback,
            owner: viewID,
            url: url,
            isPlaying: isPlaying,
            errorMessage: $errorMessage,
            options: MPVPlayerOptions(
                isRecordingInProgress: isRecordingInProgress,
                recordingStartTime: playing.recordingStartTime,
                preferKeyframeSeek: playing.catchupSessionId != nil
            ),
            streamHeaders: client.streamAuthHeaders(),
            activePlayerSession: activePlayerSession,
            networkEventLogger: networkEventLogger,
            callbacks: MPVPlayerCallbacks(
                onPositionUpdate: { position, newDuration in
                    currentPosition = position
                    duration = newDuration
                },
                onPlaybackEnded: handlePlaybackEnded,
                onPlaybackRestarted: endCatchupSeekIndicator,
                onVideoInfoUpdate: { info in
                    videoHeight = info.height
                    audioChannelLayout = info.audioChannels
                    #if os(tvOS)
                    matchDisplayMode(info)
                    #endif
                }
            ),
            onRemote: handleRemote,
            onReady: { surface in
                self.surface = surface
                isMuted = surface.player?.isMuted ?? false
                #if os(iOS)
                setupNativePiPIfNeeded()
                #endif
            }
        )
        .ignoresSafeArea()
        #if !os(tvOS)
        .onTapGesture(perform: toggleControls)
        #endif
        #if os(iOS)
        .onChange(of: isPlayerReady) {
            if isPlayerReady { setupNativePiPIfNeeded() }
        }
        #elseif os(macOS)
        .onContinuousHover { phase in
            guard case .active = phase else { return }
            if !showControls {
                withAnimation(.easeInOut(duration: 0.2)) { showControls = true }
            }
            NSCursor.setHiddenUntilMouseMoves(false)
            scheduleHideControls()
        }
        #endif
    }
}

#if DEBUG
#Preview {
    let url = URL(filePath: "/video.mp4")
    PlayerView(playing: NowPlaying(id: PlaybackID(.live(channelId: nil), openedAt: url), url: url, title: "Sample Video"))
        .environmentObject(AppState())
        .environmentObject(PVRClient())
}
#endif
