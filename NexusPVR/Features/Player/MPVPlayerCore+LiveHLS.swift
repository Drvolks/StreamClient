//
//  MPVPlayerCore+LiveHLS.swift
//  nextpvr-apple-client
//
//  Keeping flaky live HLS feeds going
//

import Foundation

nonisolated extension MPVPlayerCore {
    var isHLS: Bool { currentURL?.pathExtension.lowercased() == "m3u8" }
    var isLiveHLS: Bool { !options.isRecordingInProgress && isHLS }

    /// Tunes buffering/reconnect behavior for flaky live HLS feeds.
    /// Goal: start faster and recover quickly rather than waiting for deep cache.
    func applyLiveHLSProfileIfNeeded() {
        guard !hasAppliedLiveHLSProfile else { return }
        hasAppliedLiveHLSProfile = true
        for (name, value) in [
            ("cache-secs", "12"), ("demuxer-readahead-secs", "6"), ("cache-pause-initial", "no"),
            ("cache-pause-wait", "0.2"), ("network-timeout", "12"),
            ("stream-lavf-o", "reconnect=1,reconnect_streamed=1,reconnect_delay_max=2"), ("hls-bitrate", "min")
        ] {
            set(name, value)
        }
    }

    func shouldRecoverLiveHLS(after error: String) -> Bool {
        let error = error.lowercased()
        return isLiveHLS && [
            "timed out", "tls", "avformat_open_input() failed", "failed to recognize file format"
        ].contains(where: error.contains)
    }

    func recoverLiveHLS() {
        let now = Date()
        guard let currentURL, now.timeIntervalSince(lastLiveHLSReloadAt) >= 1.5 else { return }
        lastLiveHLSReloadAt = now
        let target = nextRecoveryURL(after: currentURL)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            print("MPV: Reloading live HLS stream (\(target.absoluteString))")
            self?.loadURL(target, isFallbackAttempt: true)
        }
    }

    private func nextRecoveryURL(after current: URL) -> URL {
        guard !masterVariantCandidates.isEmpty else {
            return [HLSVariants.primaryMirror(of: current), sourceURL].compactMap(\.self).first { $0 != current } ?? current
        }
        failedVariantURLs.insert(current.absoluteString)
        var candidates = masterVariantCandidates.filter { !failedVariantURLs.contains($0.absoluteString) }
        if candidates.isEmpty {
            // All variants failed once: reset and keep cycling.
            failedVariantURLs.removeAll()
            candidates = masterVariantCandidates
        }
        defer { recoveryVariantCursor += 1 }
        return candidates[recoveryVariantCursor % candidates.count]
    }

    func tryNextVariantAfterSegmentError(_ logText: String) -> Bool {
        guard logText.contains("hls: Error when loading first segment"),
              let currentURL, !masterVariantCandidates.isEmpty else { return false }
        failedVariantURLs.insert(currentURL.absoluteString)
        guard let next = masterVariantCandidates.first(where: { !failedVariantURLs.contains($0.absoluteString) }) else {
            return false
        }
        loadURL(next, isFallbackAttempt: true)
        return true
    }

    func tryMasterPlaylistFallbackIfNeeded() -> Bool {
        guard !hasTriedMasterPlaylistFallback, isHLS, let url = currentURL,
              url.lastPathComponent.lowercased().contains("master") else { return false }
        hasTriedMasterPlaylistFallback = true

        Task { [weak self] in
            let variants = await HLSVariants.playable(from: url)
            guard let self, let variant = variants.first, variant != url else { return }
            masterVariantCandidates = variants
            failedVariantURLs.removeAll()
            recoveryVariantCursor = 0
            recordPlayback(.warn, "Master playlist fallback → \(LogRedactor.pathAndQuery(of: variant))")
            loadURL(variant, isFallbackAttempt: true)
        }
        return true
    }
}
