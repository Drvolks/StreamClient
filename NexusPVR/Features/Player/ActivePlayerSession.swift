import AVFoundation
import Combine
import MPVPixelBufferBridge

/// Protocol for active player session management — allows test doubles and alternative implementations.
@MainActor
protocol ActivePlayerSessionManaging: AnyObject {
    /// Runs when a playback that went on without a view ends, whatever ended
    /// it. Gets where it stopped, or nil when that must not be saved because
    /// the same content is starting over.
    typealias DetachedEnd = @MainActor (_ stoppedAt: (position: Double, duration: Double)?) -> Void

    var player: MPVPlayerCore? { get }
    var bridge: MPVPixelBufferBridge? { get }
    var pipController: PiPController? { get }
    var displayLayer: AVSampleBufferDisplayLayer { get }
    /// What the player is playing, nil without a session.
    var playback: PlaybackID? { get }
    /// The player view the session belongs to: the last one set up. An older
    /// one must leave the player and the display layer alone.
    var owner: UUID? { get }
    /// What the last view knew about this playback when it left it to picture
    /// in picture; nil for a playback that never went through it.
    var viewState: PlayerViewState? { get }
    var isPiPActive: Bool { get set }
    var hasActiveSession: Bool { get }

    func takeOver(_ playback: PlaybackID, owner: UUID) -> Bool
    func createSession(_ playback: PlaybackID, player: MPVPlayerCore, bridge: MPVPixelBufferBridge)
    func setupPiP(playPauseHandler: @escaping (Bool) -> Void,
                  isPausedQuery: @escaping () -> Bool)
    func continueWithoutView(_ state: PlayerViewState, onEnd: @escaping DetachedEnd)
    func detachFromView()
    func teardown()
}

/// Singleton that holds the mpv player, bridge, and PiP controller so they
/// survive SwiftUI view lifecycle (fullScreenCover dismiss/dismantle).
/// Only used for the pixelbuffer renderer path.
///
/// It plays one thing at a time and knows which (`playback`): opening the same
/// thing again takes the running player over, opening anything else ends it.
@MainActor
final class ActivePlayerSession: ActivePlayerSessionManaging {
    private(set) var player: MPVPlayerCore?
    private(set) var bridge: MPVPixelBufferBridge?
    private(set) var pipController: PiPController?
    let displayLayer = AVSampleBufferDisplayLayer()

    private(set) var playback: PlaybackID?
    private(set) var owner: UUID?
    private(set) var viewState: PlayerViewState?
    private var onDetachedEnd: DetachedEnd?

    var isPiPActive: Bool = false
    private var restoringFromPiP: Bool = false
    private var streamStops: AnyCancellable?

    init() {
        streamStops = NotificationCenter.default.publisher(for: .liveStreamWillStop)
            .sink { [weak self] note in
                guard let url = note.object as? URL else { return }
                MainActor.assumeIsolated { self?.liveStreamWillStop(url) }
            }
    }

    /// Makes `owner` the player view of the session, about to play `playback`.
    ///
    /// Returns true when the running player is already playing it: the view
    /// takes it over as it is, and the picture-in-picture window closes.
    /// Anything else is ended here, before the caller creates its own player:
    /// both draw into the same display layer, and a provider that allows one
    /// connection would refuse the second.
    func takeOver(_ playback: PlaybackID, owner: UUID) -> Bool {
        guard hasActiveSession, self.playback == playback else {
            let startsOver = self.playback.map(playback.startsOver) ?? false
            if hasActiveSession {
                player?.recordAppEvent(startsOver ? "Close: played again from the beginning" : "Close: another stream was opened")
            }
            end(savingPosition: !startsOver)
            self.owner = owner
            return false
        }
        self.owner = owner
        onDetachedEnd = nil
        player?.recordAppEvent("Running player taken over by a new player view")
        if isPiPActive {
            // Opened again from the app rather than with the window's own
            // button: the window closes the same way, without ending playback.
            restoringFromPiP = true
            isPiPActive = false
            pipController?.stop()
        }
        return true
    }

    func createSession(_ playback: PlaybackID, player: MPVPlayerCore, bridge: MPVPixelBufferBridge) {
        if self.player != nil {
            teardown()
        }
        self.playback = playback
        self.player = player
        self.bridge = bridge
    }

    func setupPiP(playPauseHandler: @escaping (Bool) -> Void,
                  isPausedQuery: @escaping () -> Bool) {
        guard pipController == nil, let bridge else { return }

        let delegate = PiPPlaybackDelegate()
        delegate.onSetPlaying = playPauseHandler
        delegate.isPaused = isPausedQuery
        let controller = PiPController(bridge: bridge, playbackDelegate: delegate)
        controller.onStopped = { [weak self, weak controller] _ in
            guard let self, let controller, self.pipController === controller else { return }
            self.pictureInPictureStopped()
        }
        controller.onRestoreUserInterface = { [weak self, weak controller] completion in
            if let self, let controller, self.pipController === controller {
                self.pictureInPictureWantsView()
            }
            completion(true)
        }
        pipController = controller
    }

    /// The window is gone. Unless a view is there to go on with the playback,
    /// or on its way (restore), the user closed it and the playback ends.
    func pictureInPictureStopped() {
        isPiPActive = false
        if restoringFromPiP {
            restoringFromPiP = false
        } else if onDetachedEnd != nil {
            player?.recordAppEvent("Close: picture-in-picture window closed")
            teardown()
        }
    }

    /// The user asked for the full player back. AVKit asks the same when the
    /// window closes because a view took the player over: no other is needed.
    func pictureInPictureWantsView() {
        guard onDetachedEnd != nil else { return }
        restoringFromPiP = true
        isPiPActive = false
        NotificationCenter.default.post(name: .restoreFromPiP, object: nil)
    }

    /// The client is about to stop the live stream opened at `url` to open
    /// another. A window still playing it closes first: mpv would take the stop
    /// for a network drop and connect again, holding the tuner or the only
    /// connection the next channel needs.
    private func liveStreamWillStop(_ url: URL) {
        guard onDetachedEnd != nil, playback?.address == url else { return }
        player?.recordAppEvent("Close: another channel is being opened")
        teardown()
    }

    /// The player view is making way for picture in picture: the playback goes
    /// on without it.
    /// - Parameters:
    ///   - state: for the view that takes the player over later.
    ///   - onEnd: does what the view would have done on closing. Called once,
    ///     unless a view takes the player over first. No `PlayerView` exists
    ///     when the window is closed or something else is opened, so this is the
    ///     only chance to save the position and release the stream (#133).
    func continueWithoutView(_ state: PlayerViewState, onEnd: @escaping DetachedEnd) {
        restoringFromPiP = false
        viewState = state
        onDetachedEnd = onEnd
    }

    func detachFromView() {
        player?.onPositionUpdate = nil
        player?.onPlaybackEnded = nil
        player?.onPlaybackRestarted = nil
        player?.onVideoInfoUpdate = nil
    }

    func teardown() {
        end(savingPosition: true)
    }

    private func end(savingPosition: Bool) {
        let onDetachedEnd = self.onDetachedEnd
        self.onDetachedEnd = nil
        // mpv forgets the position when it closes.
        var stoppedAt: (position: Double, duration: Double)?
        if savingPosition, onDetachedEnd != nil, let player {
            stoppedAt = (player.getTimePosition(), player.shownDuration)
        }

        // Closes the window without calling `onStopped`: the controller drops
        // its delegate.
        pipController?.invalidate()
        pipController = nil
        isPiPActive = false
        restoringFromPiP = false
        player?.destroy()
        player = nil
        bridge = nil
        playback = nil
        owner = nil
        viewState = nil

        onDetachedEnd?(stoppedAt)
    }

    var hasActiveSession: Bool {
        player != nil && bridge != nil
    }
}

extension Notification.Name {
    static let restoreFromPiP = Notification.Name("restoreFromPiP")
}
