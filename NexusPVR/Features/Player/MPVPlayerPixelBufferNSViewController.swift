//
//  MPVPlayerPixelBufferNSViewController.swift
//  nextpvr-apple-client
//
//  The Mac player surface
//

#if os(macOS)
import AppKit
import AVFoundation
import MPVPixelBufferBridge
import SwiftUI

final class MPVPlayerPixelBufferNSViewController: NSViewController, MPVPlayerSurface {
    /// The controller whose player is running. mpv hands its frames to the
    /// last bridge attached, so there can only be one.
    private static weak var active: MPVPlayerPixelBufferNSViewController?

    private(set) var player: MPVPlayerCore?
    private let displayLayer = AVSampleBufferDisplayLayer()
    private lazy var bridge = MPVPixelBufferBridge(displayLayer: displayLayer)
    private let displayMeter = DisplayMeter()

    override func loadView() {
        let v = NSView(frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
        // Set layer before wantsLayer for layer-hosting mode
        v.layer = CALayer()
        v.wantsLayer = true
        view = v
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = NSColor.black.cgColor
        v.layer?.addSublayer(displayLayer)
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        updateDisplayLayerGeometry()
    }

    private func updateDisplayLayerGeometry() {
        displayLayer.fit(displayAspect: player?.videoDisplayAspect, in: view.bounds)
    }

    func setup(
        options: MPVPlayerOptions, errorBinding: Binding<String?>, callbacks: MPVPlayerCallbacks,
        networkEventLogger: any NetworkEventLogging
    ) {
        loadViewIfNeeded()
        // SwiftUI builds the next player before it takes the previous one
        // apart. End that one now: a provider that allows one connection would
        // refuse the second.
        Self.active?.cleanup()
        Self.active = self
        bridge.attach()

        let player = MPVPlayerCore(networkEventLogger: networkEventLogger)
        self.player = player
        guard player.setup(options, errorBinding: errorBinding) else { return }
        player.callbacks = callbacks
        // Fired on mpv's VO thread when the video format changes; the new
        // aspect ratio only becomes readable at that point.
        bridge.onReconfig = { [weak self] _, _, _ in
            MPVPlayerCore.scheduleOnMain { self?.updateDisplayLayerGeometry() }
        }
        // Safety net in case the aspect wasn't readable yet at reconfig time.
        player.callbacks.onVideoInfoUpdate = { [weak self] info in
            self?.updateDisplayLayerGeometry()
            callbacks.onVideoInfoUpdate?(info)
        }
    }

    func flushDisplay() {
        Task { bridge.flush() }
    }

    func videoStats() async -> VideoStats? {
        guard let stats = await player?.videoStats() else { return nil }
        return await displayMeter.measure(stats, layer: displayLayer)
    }

    func cleanup() {
        player?.destroy()
        player = nil
    }
}
#endif
