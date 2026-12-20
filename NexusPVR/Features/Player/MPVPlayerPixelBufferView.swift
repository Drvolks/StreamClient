//
//  MPVPlayerPixelBufferView.swift
//  nextpvr-apple-client
//
//  iOS/tvOS PixelBuffer view implementation — extracted from PlayerView.swift
//

#if os(iOS) || os(tvOS)

import UIKit
import SwiftUI
import AVFoundation
import MPVPixelBufferBridge

class MPVPlayerPixelBufferView: UIView {
    private let session: any ActivePlayerSessionManaging
    private let networkEventLogger: any NetworkEventLogging
    var isPaused: Bool { session.player?.isPaused ?? true }
    var onPositionUpdate: ((Double, Double) -> Void)?
    var onPlaybackEnded: (() -> Void)?
    var onPlaybackRestarted: (() -> Void)?
    var onVideoInfoUpdate: ((String?, Int?, String?, String?, Int64, String?, Double) -> Void)?
    var recordingMonitor: MPVRecordingMonitor? { session.player?.recordingMonitor }
    private(set) var isReconnected = false

    #if os(tvOS)
    var onPlayPause: (() -> Void)?
    var onSeekForward: ((Int) -> Void)?
    var onSeekBackward: ((Int) -> Void)?
    var onSelect: (() -> Void)?
    var onMenu: (() -> Void)?
    var onUpArrow: (() -> Void)?
    var onLeftArrow: (() -> Bool)?
    var onRightArrow: (() -> Bool)?
    var onDownArrow: (() -> Bool)?
    var onSelectOverride: (() -> Bool)?
    var onMenuOverride: (() -> Bool)?
    override var canBecomeFocused: Bool { true }
    #endif

    init(frame: CGRect, session: any ActivePlayerSessionManaging, networkEventLogger: any NetworkEventLogging) {
        self.session = session
        self.networkEventLogger = networkEventLogger
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        self.session = Dependencies.playerSession
        self.networkEventLogger = Dependencies.networkEventLogger
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        isOpaque = true
        backgroundColor = .black
        isUserInteractionEnabled = true
        autoresizingMask = [.flexibleWidth, .flexibleHeight]

        let displayLayer = session.displayLayer
        displayLayer.backgroundColor = UIColor.black.cgColor
        layer.addSublayer(displayLayer)
        updateDisplayLayerGeometry()

        #if os(tvOS)
        for direction: UISwipeGestureRecognizer.Direction in [.left, .right, .up, .down] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
            swipe.direction = direction
            addGestureRecognizer(swipe)
        }
        #endif
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if session.displayLayer.superlayer !== layer {
            layer.addSublayer(session.displayLayer)
        }
        updateDisplayLayerGeometry()
    }

    /// Callable from mpv's threads — the geometry update itself is main-thread only.
    private nonisolated func updateDisplayLayerGeometryOnMain() {
        MPVPlayerCore.scheduleOnMain { [weak self] in
            self?.updateDisplayLayerGeometry()
        }
    }

    /// The pixelbuffer VO delivers frames at the coded resolution, and only
    /// those decoded in hardware carry sample-aspect metadata: anamorphic
    /// streams decoded in software would render squeezed if the layer simply
    /// fit the pixel grid. Size the layer to mpv's display aspect and let the
    /// frames fill it instead (#152). Falls back to plain aspect-fit while the
    /// aspect is still unknown.
    private func updateDisplayLayerGeometry() {
        let displayLayer = session.displayLayer
        if let aspect = session.player?.videoDisplayAspect {
            displayLayer.videoGravity = .resize
            displayLayer.frame = VideoAspectCorrection.fittedRect(displayAspect: aspect, in: bounds)
        } else {
            displayLayer.videoGravity = .resizeAspect
            displayLayer.frame = bounds
        }
    }

    func setup(errorBinding: Binding<String?>?, isRecordingInProgress: Bool = false, recordingStartTime: Date? = nil, preferKeyframeSeek: Bool = false) {
        if session.hasActiveSession {
            isReconnected = true
            wireCallbacks()
            DispatchQueue.main.async { [weak self] in
                self?.onPlaybackEnded = nil // Don't re-trigger ended on reconnect
            }
            return
        }

        #if os(iOS) || os(tvOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif

        let bridge = MPVPixelBufferBridge(displayLayer: session.displayLayer)
        bridge.attach()

        let player = MPVPlayerCore(networkEventLogger: networkEventLogger)
        guard player.setup(errorBinding: errorBinding, isRecordingInProgress: isRecordingInProgress, recordingStartTime: recordingStartTime, preferKeyframeSeek: preferKeyframeSeek) else {
            return
        }

        session.createSession(player: player, bridge: bridge)
        wireCallbacks()
    }

    private func wireCallbacks() {
        // Fired on mpv's VO thread when the video format changes; the new
        // aspect ratio only becomes readable at that point.
        session.bridge?.onReconfig = { [weak self] _, _, _ in
            self?.updateDisplayLayerGeometryOnMain()
        }
        session.player?.onPositionUpdate = { [weak self] position, duration in
            self?.onPositionUpdate?(position, duration)
        }
        session.player?.onPlaybackEnded = { [weak self] in
            self?.onPlaybackEnded?()
        }
        session.player?.onPlaybackRestarted = { [weak self] in
            self?.onPlaybackRestarted?()
        }
        session.player?.onVideoInfoUpdate = { [weak self] codec, width, hwdec, audioChannels, dropped, gamma, fps in
            // Safety net in case the aspect wasn't readable yet at reconfig
            // time; this callback can arrive off the main thread.
            self?.updateDisplayLayerGeometryOnMain()
            self?.onVideoInfoUpdate?(codec, width, hwdec, audioChannels, dropped, gamma, fps)
        }
    }

    func loadURL(_ url: URL) {
        guard !isReconnected else { return }
        session.player?.loadURL(url)
    }

    func setMuted(_ muted: Bool) { session.player?.setMuted(muted) }
    var isMuted: Bool { session.player?.isMuted ?? false }

    func setStreamHeaders(_ headers: [String: String]) {
        session.player?.setStreamHeaders(headers)
    }

    func play() { session.player?.play() }
    func pause() { session.player?.pause() }

    func seek(seconds: Int) {
        session.player?.seek(seconds: seconds)
        Task { @MainActor in session.bridge?.flush() }
    }

    func seekTo(position: Double) {
        session.player?.seekTo(position: position)
        Task { @MainActor in session.bridge?.flush() }
    }

    func startRecordingMonitor(url: URL) {
        session.player?.startRecordingMonitor(url: url)
    }

    func startPositionPolling() {
        session.player?.startPositionPolling()
    }

    func getTrackList() -> [MPVTrack] { session.player?.getTrackList() ?? [] }
    func setAudioTrack(_ trackId: Int) { session.player?.setAudioTrack(trackId) }
    func setSubtitleTrack(_ trackId: Int?) { session.player?.setSubtitleTrack(trackId) }
    func getSubtitleText() -> String? { session.player?.getSubtitleText() }

    func cleanup() {
        if session.isPiPActive {
            session.detachFromView()
            onPositionUpdate = nil
            onPlaybackEnded = nil
            onPlaybackRestarted = nil
            onVideoInfoUpdate = nil
            return
        }
        session.teardown()
        onPositionUpdate = nil
        onPlaybackEnded = nil
        onPlaybackRestarted = nil
        onVideoInfoUpdate = nil
    }

    #if os(tvOS)
    private var seekTimer: Timer?
    private var seekDirection: Int = 0
    private var seekTickCount: Int = 0

    private func seekMultiplier(for tick: Int) -> Int {
        // Hold-to-scrub acceleration: longer holds take bigger steps.
        if tick < 8 { return 1 }
        if tick < 16 { return 2 }
        if tick < 28 { return 4 }
        return 8
    }

    private func fireHoldSeek() {
        let multiplier = seekMultiplier(for: seekTickCount)
        if seekDirection < 0 {
            onSeekBackward?(multiplier)
        } else {
            onSeekForward?(multiplier)
        }
        seekTickCount += 1
    }

    private func startSeeking(direction: Int) {
        stopSeeking()
        seekDirection = direction
        seekTickCount = 0
        fireHoldSeek()
        seekTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.fireHoldSeek()
        }
    }

    private func stopSeeking() {
        seekTimer?.invalidate()
        seekTimer = nil
        seekDirection = 0
        seekTickCount = 0
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            DispatchQueue.main.async {
                self.setNeedsFocusUpdate()
                self.updateFocusIfNeeded()
            }
        }
    }

    @objc private func handleSwipe(_ gesture: UISwipeGestureRecognizer) {
        switch gesture.direction {
        case .left:
            if onLeftArrow?() != true {
                onSeekBackward?(1)
            }
        case .right:
            if onRightArrow?() != true {
                onSeekForward?(1)
            }
        case .up:
            onUpArrow?()
        case .down:
            _ = onDownArrow?()
        default:
            break
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            switch press.type {
            case .playPause:
                onPlayPause?()
                return
            case .leftArrow:
                if onLeftArrow?() != true {
                    startSeeking(direction: -1)
                }
                return
            case .rightArrow:
                if onRightArrow?() != true {
                    startSeeking(direction: 1)
                }
                return
            case .upArrow:
                onUpArrow?()
                return
            case .downArrow:
                onDownArrow?()
                return
            case .select:
                if onSelectOverride?() != true {
                    onSelect?()
                }
                return
            case .menu:
                print("[tvOS] menu pressed, hasOverride=\(onMenuOverride != nil)")
                if onMenuOverride?() != true {
                    onMenu?()
                }
                return
            default:
                break
            }
        }
        super.pressesBegan(presses, with: event)
    }

    override func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if press.type == .leftArrow || press.type == .rightArrow {
                return
            }
        }
        super.pressesChanged(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if press.type == .leftArrow || press.type == .rightArrow {
                stopSeeking()
                return
            }
        }
        super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        stopSeeking()
        super.pressesCancelled(presses, with: event)
    }
    #endif
}

#endif // os(iOS) || os(tvOS)
