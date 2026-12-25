//
//  PlayerView+Remote.swift
//  nextpvr-apple-client
//
//  The Siri Remote, and the TV's display mode
//

import SwiftUI

#if os(tvOS)
extension PlayerView {
    /// The mpv view keeps the focus and sends every press here; the controls
    /// and the panel are display only. Returns false when there was nothing to
    /// act on, so left and right skip while the panel is closed.
    func handleRemote(_ command: PlayerRemoteCommand) -> Bool {
        switch command {
        case .playPause:
            isPlaying.toggle()
            showControlsForAWhile()
        case .seek(let steps):
            let seconds = steps * (steps < 0 ? seekBackwardTime : seekForwardTime)
            // NextPVR can't seek an open `/live` response, so the stream has to be
            // reopened at a byte offset instead of issuing an mpv seek, which only
            // moves inside the demuxer cache and leaves the viewer permanently
            // behind the live edge after a pause (#126).
            if canSeekLive { seekLiveBy(Double(seconds)) } else { skip(seconds) }
            showControlsForAWhile()
        case .select:
            if showSettingsPanel { chooseFocusedPanelRow() } else { toggleControls() }
        case .menu:
            if showSettingsPanel {
                dismissSettingsPanel()
            } else {
                close("Close requested: Menu/Back pressed on the video")
            }
        case .up:
            if !showSettingsPanel {
                openSettingsPanel()
            } else if focusedPanelRow >= 0 {
                focusedPanelRow -= 1
            } else {
                dismissSettingsPanel()
            }
        case .down, .left, .right:
            guard showSettingsPanel else { return false }
            if command != .down {
                moveSettingsTab(by: command == .left ? -1 : 1)
            } else if focusedPanelRow < panelRows.count - 1 {
                focusedPanelRow += 1
            }
        }
        return true
    }

    private func showControlsForAWhile() {
        withAnimation(.easeInOut(duration: 0.2)) { showControls = true }
        scheduleHideControls()
    }

    private func chooseFocusedPanelRow() {
        if panelRows.indices.contains(focusedPanelRow) { panelRows[focusedPanelRow].choose() }
    }

    /// Going past the first or last tab closes the panel.
    private func moveSettingsTab(by step: Int) {
        let tabs = StreamSettingsTab.allCases
        let index = (tabs.firstIndex(of: settingsTab) ?? 0) + step
        guard tabs.indices.contains(index) else { return dismissSettingsPanel() }
        withAnimation(.easeInOut(duration: 0.15)) { settingsTab = tabs[index] }
        focusedPanelRow = -1
    }

    /// Has the TV follow the video's frame rate and dynamic range, once they
    /// are known and again if they change.
    func matchDisplayMode(_ info: MPVVideoInfo) {
        // The view being replaced still hears from its player for a moment.
        guard activePlayerSession.playback == playback, let gamma = info.gamma else { return }
        let matcher = DisplayModeMatcher.shared
        let request = DisplayModeRequest(gamma: gamma, fps: info.fps, height: info.height)
        guard matcher.request(request) else { return }
        logPlayerEvent("Display mode requested: \(request?.label ?? "default")"
            + (matcher.isAllowedBySettings ? "" : " (Match Content is off in the Apple TV's settings)"))
    }
}
#else
extension PlayerView {
    func handleRemote(_ command: PlayerRemoteCommand) -> Bool { false }
}
#endif
