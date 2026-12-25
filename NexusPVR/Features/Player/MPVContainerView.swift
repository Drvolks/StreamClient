//
//  MPVContainerView.swift
//  nextpvr-apple-client
//
//  The SwiftUI side of the player surface: opens the stream in it and tells
//  it to play or pause
//

import SwiftUI

struct MPVContainerView {
    let playback: PlaybackID
    /// The `PlayerView` this belongs to — see `ActivePlayerSession.owner`.
    let owner: UUID
    let url: URL
    let isPlaying: Bool
    let errorMessage: Binding<String?>
    let options: MPVPlayerOptions
    let streamHeaders: [String: String]
    let activePlayerSession: any ActivePlayerSessionManaging
    let networkEventLogger: any NetworkEventLogging
    let callbacks: MPVPlayerCallbacks
    /// tvOS only.
    let onRemote: (PlayerRemoteCommand) -> Bool
    let onReady: (any MPVPlayerSurface) -> Void

    /// - Parameter isRunning: a player taken over is already playing this.
    private func start(_ surface: any MPVPlayerSurface, isRunning: Bool) {
        if let player = surface.player {
            player.setStreamHeaders(streamHeaders)
            if !isRunning { player.loadURL(url) }
            player.startPositionPolling()
            if options.isRecordingInProgress { player.startRecordingMonitor(url: url) }
        }
        DispatchQueue.main.async { onReady(surface) }
    }

    private func update(_ surface: any MPVPlayerSurface) {
        if isPlaying { surface.player?.play() } else { surface.player?.pause() }
    }
}

#if os(macOS)
extension MPVContainerView: NSViewControllerRepresentable {
    func makeNSViewController(context: Context) -> MPVPlayerPixelBufferNSViewController {
        let controller = MPVPlayerPixelBufferNSViewController()
        controller.setup(
            options: options, errorBinding: errorMessage, callbacks: callbacks, networkEventLogger: networkEventLogger
        )
        start(controller, isRunning: false)
        return controller
    }

    func updateNSViewController(_ controller: MPVPlayerPixelBufferNSViewController, context: Context) {
        update(controller)
    }

    static func dismantleNSViewController(_ controller: MPVPlayerPixelBufferNSViewController, coordinator: ()) {
        controller.cleanup()
    }
}
#else
extension MPVContainerView: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVPlayerPixelBufferView {
        let view = MPVPlayerPixelBufferView(session: activePlayerSession, networkEventLogger: networkEventLogger)
        view.setup(playback, owner: owner, options: options, errorBinding: errorMessage, callbacks: callbacks)
        start(view, isRunning: view.isReconnected)
        return view
    }

    func updateUIView(_ view: MPVPlayerPixelBufferView, context: Context) {
        update(view)
        #if os(tvOS)
        view.onRemote = onRemote
        #endif
    }

    static func dismantleUIView(_ view: MPVPlayerPixelBufferView, coordinator: ()) {
        view.cleanup()
    }
}
#endif
