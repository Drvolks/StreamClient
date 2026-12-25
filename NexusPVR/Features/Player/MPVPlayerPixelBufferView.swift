//
//  MPVPlayerPixelBufferView.swift
//  nextpvr-apple-client
//
//  The iOS and tvOS player surface
//

#if !os(macOS)
import AVFoundation
import MPVPixelBufferBridge
import SwiftUI
import UIKit

final class MPVPlayerPixelBufferView: UIView, MPVPlayerSurface {
    private let session: any ActivePlayerSessionManaging
    private let networkEventLogger: any NetworkEventLogging
    /// The player this view was set up with. Not the session's: that one can
    /// already be playing something else while this view is being removed.
    private(set) weak var player: MPVPlayerCore?
    private var owner: UUID?
    private let displayMeter = DisplayMeter()
    /// Whether the session's player and display layer are still this view's.
    private var ownsSession: Bool { owner != nil && session.owner == owner }
    /// Whether `setup` took over a player that is already playing.
    private(set) var isReconnected = false

    #if os(tvOS)
    /// Returns false when the command had nothing to act on.
    var onRemote: ((PlayerRemoteCommand) -> Bool)?
    private var seekTimer: Timer?
    private var seekTick = 0
    override var canBecomeFocused: Bool { true }
    #endif

    init(session: any ActivePlayerSessionManaging, networkEventLogger: any NetworkEventLogging) {
        self.session = session
        self.networkEventLogger = networkEventLogger
        super.init(frame: .zero)
        isOpaque = true
        backgroundColor = .black
        isUserInteractionEnabled = true
        autoresizingMask = [.flexibleWidth, .flexibleHeight]

        session.displayLayer.backgroundColor = UIColor.black.cgColor
        layer.addSublayer(session.displayLayer)
        updateDisplayLayerGeometry()

        #if os(tvOS)
        for direction: UISwipeGestureRecognizer.Direction in [.left, .right, .up, .down] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
            swipe.direction = direction
            addGestureRecognizer(swipe)
        }
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard ownsSession else { return }
        if session.displayLayer.superlayer !== layer {
            layer.addSublayer(session.displayLayer)
        }
        updateDisplayLayerGeometry()
    }

    private func updateDisplayLayerGeometry() {
        session.displayLayer.fit(displayAspect: player?.videoDisplayAspect, in: bounds)
    }

    /// - Parameter owner: the `PlayerView` this view belongs to.
    func setup(
        _ playback: PlaybackID, owner: UUID, options: MPVPlayerOptions, errorBinding: Binding<String?>,
        callbacks: MPVPlayerCallbacks
    ) {
        self.owner = owner
        isReconnected = session.takeOver(playback, owner: owner)
        if isReconnected {
            player = session.player
            player?.errorBinding = errorBinding
        } else {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)

            let bridge = MPVPixelBufferBridge(displayLayer: session.displayLayer)
            bridge.attach()
            let player = MPVPlayerCore(networkEventLogger: networkEventLogger)
            guard player.setup(options, errorBinding: errorBinding) else { return }
            session.createSession(playback, player: player, bridge: bridge)
            self.player = player
        }

        // Fired on mpv's VO thread when the video format changes; the new
        // aspect ratio only becomes readable at that point.
        session.bridge?.onReconfig = { [weak self] _, _, _ in
            MPVPlayerCore.scheduleOnMain {
                guard let self, self.ownsSession else { return }
                self.updateDisplayLayerGeometry()
            }
        }
        player?.callbacks = callbacks
        // Safety net in case the aspect wasn't readable yet at reconfig time.
        player?.callbacks.onVideoInfoUpdate = { [weak self] info in
            guard let self else { return }
            if ownsSession { updateDisplayLayerGeometry() }
            callbacks.onVideoInfoUpdate?(info)
        }
    }

    func flushDisplay() {
        Task {
            guard ownsSession else { return }
            session.bridge?.flush()
        }
    }

    func videoStats() async -> VideoStats? {
        guard ownsSession, let stats = await player?.videoStats() else { return nil }
        return await displayMeter.measure(stats, layer: session.displayLayer)
    }

    func cleanup() {
        // Once another view has the session, the player is no longer this
        // view's to close.
        guard ownsSession else { return }
        if session.isPiPActive {
            session.detachFromView()
        } else {
            session.teardown()
        }
    }

    // MARK: - Siri Remote

    #if os(tvOS)
    @discardableResult
    private func send(_ command: PlayerRemoteCommand) -> Bool {
        onRemote?(command) ?? false
    }

    private func startSeeking(_ direction: Int) {
        stopSeeking()
        seekTick = 0
        send(.seek(direction))
        seekTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.seekTick += 1
                self.send(.seek(direction * PlayerRemoteCommand.holdMultiplier(tick: self.seekTick)))
            }
        }
    }

    private func stopSeeking() {
        seekTimer?.invalidate()
        seekTimer = nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async {
            self.setNeedsFocusUpdate()
            self.updateFocusIfNeeded()
        }
    }

    @objc private func handleSwipe(_ gesture: UISwipeGestureRecognizer) {
        switch gesture.direction {
        case .left: if !send(.left) { send(.seek(-1)) }
        case .right: if !send(.right) { send(.seek(1)) }
        case .up: send(.up)
        case .down: send(.down)
        default: break
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            switch press.type {
            case .playPause: send(.playPause)
            case .leftArrow: if !send(.left) { startSeeking(-1) }
            case .rightArrow: if !send(.right) { startSeeking(1) }
            case .upArrow: send(.up)
            case .downArrow: send(.down)
            case .select: send(.select)
            case .menu: send(.menu)
            default: continue
            }
            return
        }
        super.pressesBegan(presses, with: event)
    }

    private func isSkip(_ presses: Set<UIPress>) -> Bool {
        presses.contains { $0.type == .leftArrow || $0.type == .rightArrow }
    }

    override func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if !isSkip(presses) { super.pressesChanged(presses, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if isSkip(presses) { stopSeeking() } else { super.pressesEnded(presses, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        stopSeeking()
        super.pressesCancelled(presses, with: event)
    }
    #endif
}
#endif
