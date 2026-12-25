//
//  MPVPlayerCore+Properties.swift
//  nextpvr-apple-client
//
//  Reading and writing mpv properties
//

import Foundation
import Libmpv
import os

nonisolated extension MPVPlayerCore {
    /// nil when the property is unavailable or empty.
    func string(_ name: String) -> String? {
        guard let mpv, let cString = mpv_get_property_string(mpv, name) else { return nil }
        defer { mpv_free(cString) }
        return String(cString: cString).nonEmpty
    }

    func double(_ name: String) -> Double? {
        var value: Double = 0
        guard let mpv, mpv_get_property(mpv, name, MPV_FORMAT_DOUBLE, &value) >= 0, value.isFinite else { return nil }
        return value
    }

    /// nil for a rate or a size mpv doesn't know yet, which it reports as 0.
    func positive(_ name: String) -> Double? {
        double(name).flatMap { $0 > 0 ? $0 : nil }
    }

    func int(_ name: String) -> Int? {
        var value: Int64 = 0
        guard let mpv, mpv_get_property(mpv, name, MPV_FORMAT_INT64, &value) >= 0 else { return nil }
        return Int(value)
    }

    func flag(_ name: String) -> Bool? {
        var value: Int32 = 0
        guard let mpv, mpv_get_property(mpv, name, MPV_FORMAT_FLAG, &value) >= 0 else { return nil }
        return value != 0
    }

    @discardableResult
    func set(_ name: String, _ value: String) -> Bool {
        guard let mpv else { return false }
        let result = mpv_set_property_string(mpv, name, value)
        if result < 0 { print("MPV: Failed to set \(name): \(result)") }
        return result >= 0
    }

    /// Returns why the command failed, nil when mpv took it.
    @discardableResult
    func command(_ command: String) -> String? {
        guard let mpv else { return "no player" }
        let result = mpv_command_string(mpv, command)
        guard result < 0 else { return nil }
        let error = "\(String(cString: mpv_error_string(result))) (\(result))"
        print("MPV: \(command.prefix { $0 != " " }) command failed: \(error)")
        return error
    }

    // MARK: - What is playing

    /// Display aspect ratio (width / height) of the current video as reported
    /// by mpv, which folds in the stream's sample aspect ratio. `nil` while no
    /// video is loaded or the aspect is unknown. Used by the PixelBuffer
    /// renderer: only frames decoded in hardware carry their own aspect (#152).
    var videoDisplayAspect: Double? { positive("video-params/aspect") }

    func getSubtitleText() -> String? { string("sub-text") }

    func getVideoInfo() -> MPVVideoInfo {
        MPVVideoInfo(
            codec: string("video-codec"),
            width: int("width"),
            height: int("height"),
            hwdec: string("hwdec-current"),
            audioChannels: int("audio-params/channel-count").map(MPVTrack.channelLabel),
            gamma: string("video-params/gamma"),
            fps: double("container-fps") ?? 0
        )
    }

    func getTrackList() -> [MPVTrack] {
        (0..<(int("track-list/count") ?? 0)).compactMap { index in
            let track = "track-list/\(index)/"
            guard let type = string(track + "type") else { return nil }
            return MPVTrack(
                id: int(track + "id") ?? 0,
                type: type,
                title: string(track + "title"),
                lang: string(track + "lang"),
                codec: string(track + "codec"),
                channels: string(track + "demux-channel-count"),
                bitrate: int(track + "demux-bitrate").flatMap { $0 > 0 ? $0 : nil },
                isSelected: flag(track + "selected") ?? false,
                isVisualImpaired: flag(track + "visual-impaired") ?? false,
                isHearingImpaired: flag(track + "hearing-impaired") ?? false
            )
        }
    }

    /// mpv's auto-selection ignores the visual/hearing-impaired flags, so a
    /// DVB audio-description stream listed first in the PMT wins by track id.
    /// Move to the regular mix when one exists (issue: Harry Potter commentary).
    func avoidAccessibilityAudioTrackIfNeeded() {
        guard let targetId = MPVTrack.regularAudioTrackToSelect(in: getTrackList()) else { return }
        print("MPV: Auto-selected audio track is an accessibility track, switching to \(targetId)")
        set("aid", "\(targetId)")
    }

    /// mpv's side of the Video panel; nil until a video is playing.
    func videoStats() async -> VideoStats? {
        await withCheckedContinuation { continuation in
            videoStatsQueue.async { [self] in
                continuation.resume(returning: readVideoStats())
            }
        }
    }

    private func readVideoStats() -> VideoStats? {
        guard !isDestroyed, let codec = string("video-codec") else { return nil }
        var stats = VideoStats()
        stats.codec = codec
        stats.width = int("width")
        stats.height = int("height")
        // Frames decoded in hardware have their real format in "hw-pixelformat".
        stats.pixelFormat = string("video-params/hw-pixelformat") ?? string("video-params/pixelformat")
        stats.primaries = string("video-params/primaries")
        stats.gamma = string("video-params/gamma")
        stats.isInterlaced = flag("video-frame-info/interlaced") ?? false
        stats.isDeinterlacing = flag("deinterlace-active") ?? false
        stats.containerFps = positive("container-fps")
        stats.timestampFps = positive("estimated-vf-fps")
        stats.bitrate = double("video-bitrate")
        stats.hwdec = string("hwdec-current")
        stats.droppedFrames = Int64(int("frame-drop-count") ?? 0)
        stats.isPaused = flag("pause") == true || flag("paused-for-cache") == true
        stats.avSync = double("avsync")
        stats.bufferedSeconds = double("demuxer-cache-duration")
        stats.health = streamHealth.withLock { $0 }
        return stats
    }
}
