//
//  PlayerView+Overlays.swift
//  nextpvr-apple-client
//
//  What the player shows over the video besides its controls
//

import SwiftUI

extension PlayerView {
    var loadingOverlay: some View {
        ZStack {
            Color.black
            ProgressView()
                .scaleEffect(1.5)
                .tint(.white)
            #if !os(tvOS)
            // Close button always available, even while loading
            closeButton
                .accessibilityIdentifier("player-close-button")
                .padding([.top, .leading], 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            #endif
        }
        .ignoresSafeArea()
    }

    func errorOverlay(_ error: String) -> some View {
        VStack {
            #if !os(tvOS)
            // Show close button over the error when controls are not accessible
            if !isPlayerReady {
                closeButton
                    .padding(.top, Theme.spacingSM)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            #endif
            Spacer()
            VStack(spacing: Theme.spacingSM) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2)
                Text(error)
            }
            .foregroundStyle(.white)
            .padding()
            .background(Color.red.opacity(0.8), in: RoundedRectangle(cornerRadius: Theme.cornerRadiusSM))
            .padding()
        }
    }

    /// Stream-quality fallback notice. Informational, not an error: the
    /// stream is playing, just not at the requested quality, so it sits
    /// apart from the red error overlay and clears itself.
    func qualityOverlay(_ notice: String) -> some View {
        VStack {
            HStack(spacing: Theme.spacingSM) {
                Image(systemName: "exclamationmark.circle")
                Text(notice)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote)
            .foregroundStyle(.white)
            .padding(Theme.spacingSM)
            .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: Theme.cornerRadiusSM))
            .padding(Theme.spacingMD)
            #if !os(tvOS)
            .onTapGesture { showQualityNotice(nil) }
            #endif
            Spacer()
        }
        .transition(.opacity)
    }

    #if os(macOS)
    /// Hidden buttons — must have non-zero frame to receive events
    var keyboardShortcuts: some View {
        VStack {
            Button("") { close() }
                .keyboardShortcut(.escape, modifiers: [])
            Button("") { isPlaying.toggle() }
                .keyboardShortcut(.space, modifiers: [])
            if !isLiveStream {
                Button("") { skip(-seekBackwardTime) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { skip(seekForwardTime) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
            }
        }
        .frame(width: 1, height: 1)
        .opacity(0.01)
        .allowsHitTesting(false)
    }
    #endif

    // MARK: - Quality notice

    /// Takes the client's fallback notice, shows it, and clears it from the
    /// client so a later channel change reports its own outcome. Auto-hides:
    /// the stream is playing fine, so the banner shouldn't sit over the video.
    func adoptQualityNotice() {
        guard let notice = client.streamQualityNotice else { return }
        client.clearStreamQualityNotice()
        showQualityNotice(notice)
        qualityNoticeTask = Task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { showQualityNotice(nil) }
        }
    }

    private func showQualityNotice(_ notice: String?) {
        qualityNoticeTask?.cancel()
        withAnimation(.easeInOut(duration: Theme.animationDuration)) { qualityNotice = notice }
    }
}
