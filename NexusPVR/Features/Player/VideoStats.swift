//
//  VideoStats.swift
//  nextpvr-apple-client
//
//  One reading of the playing video, for the player's Video panel.
//

import Foundation

/// What the Video panel shows, read once a second while it is open.
///
/// `streamRows` is what the server sends and `playbackRows` what the player
/// makes of it, so a choppy channel can be blamed on one or the other.
///
/// mpv's `vo-delayed-frame-count`, `mistimed-frame-count` and
/// `decoder-frame-drop-count` are left out on purpose: they stay at 0 with
/// `vo=pixelbuffer` (no vsync reports) and `framedrop=vo`.
nonisolated struct VideoStats: Equatable, Sendable {
    // Stream
    var codec: String?
    var width: Int?
    var height: Int?
    var pixelFormat: String?
    var primaries: String?
    var gamma: String?
    var isInterlaced = false
    var isDeinterlacing = false
    /// The rate the stream announces.
    var containerFps: Double?
    /// mpv's average over the timestamps of the last 100 frames, after
    /// deinterlacing. A single gap, such as the one before the first keyframe
    /// of a live stream, throws it far off until those frames have passed.
    var timestampFps: Double?
    /// Bits per second.
    var bitrate: Double?
    var health = StreamHealth()

    // Playback
    var hwdec: String?
    /// Frames mpv skipped because they were already late.
    var droppedFrames: Int64 = 0
    var isPaused = false
    /// Seconds between audio and video.
    var avSync: Double?
    var bufferedSeconds: Double?
    /// Frames the display layer has received since it was created. Counted
    /// after mpv's drops, unlike anything mpv reports.
    var displayedFrameCount: Int?
    /// System uptime at the time of `displayedFrameCount`.
    var displayedFrameCountAt: TimeInterval = 0
    /// Refresh rate of the screen, in Hz.
    var refreshRate: Double?
    /// Frames per second shown since the previous reading.
    var displayedFps: Double?

    /// Works out `displayedFps` from the previous reading. Stays nil across a
    /// pause, which would otherwise read as frames missing.
    mutating func updateDisplayedFps(since previous: VideoStats?) {
        guard let previous, !isPaused, !previous.isPaused,
              let count = displayedFrameCount, let before = previous.displayedFrameCount,
              count >= before else {
            displayedFps = nil
            return
        }
        let elapsed = displayedFrameCountAt - previous.displayedFrameCountAt
        displayedFps = elapsed > 0.1 ? Double(count - before) / elapsed : nil
    }

    /// The rate the player has to keep up with: the announced one, which the
    /// deinterlacer doubles by making a frame of each field. `timestampFps`
    /// only tells the streams that already announce their fields.
    var expectedFps: Double? {
        guard let containerFps else { return timestampFps }
        guard isDeinterlacing else { return containerFps }
        if let timestampFps, abs(timestampFps - containerFps) < containerFps * 0.1 { return containerFps }
        return containerFps * 2
    }

    /// Fewer frames shown than the stream calls for. The margin covers one
    /// frame more or less in a one-second reading at 24 fps.
    var isShowingTooFewFrames: Bool {
        guard let displayedFps, let expectedFps else { return false }
        return displayedFps < expectedFps * 0.92
    }

    /// True when frames can't all stay on screen equally long, e.g. 50 fps at
    /// 60 Hz: motion judders although nothing is dropped. Screens above 60 Hz
    /// adapt their rate, so they are left alone.
    var hasUnevenCadence: Bool {
        guard let refreshRate, let expectedFps, expectedFps > 0, refreshRate > 0, refreshRate <= 61 else { return false }
        let refreshesPerFrame = refreshRate / expectedFps
        return abs(refreshesPerFrame - max(1, refreshesPerFrame.rounded())) > 0.02
    }

    // MARK: - Rows

    var streamRows: [VideoStatsRow] {
        var rows: [VideoStatsRow] = []
        if let width, let height {
            rows.append(VideoStatsRow("Resolution", "\(width)×\(height)"))
        }
        if let codec {
            rows.append(VideoStatsRow("Codec", Self.codecName(codec)))
        }
        if let containerFps {
            rows.append(VideoStatsRow("Frame Rate", "\(Self.rate(containerFps)) fps"))
        }
        if codec != nil {
            rows.append(VideoStatsRow("Scan", scanLabel))
        }
        if let bitrate, bitrate > 0 {
            rows.append(VideoStatsRow("Bitrate", Self.bitrateLabel(bitrate)))
        }
        if let pixelFormat {
            rows.append(VideoStatsRow("Pixel Format", pixelFormat))
        }
        if let primaries {
            rows.append(VideoStatsRow("Primaries", primaries.uppercased()))
        }
        if let gamma {
            rows.append(VideoStatsRow("Dynamic Range", Self.dynamicRangeLabel(gamma)))
        }
        rows.append(VideoStatsRow("Stream Errors", "\(health.errorCount)", isWarning: health.errorCount > 0))
        return rows
    }

    var playbackRows: [VideoStatsRow] {
        var rows: [VideoStatsRow] = []
        rows.append(VideoStatsRow("Decoder", decoderLabel))
        if let displayedFps, let expectedFps {
            rows.append(VideoStatsRow(
                "Shown",
                "\(Self.wholeRate(displayedFps)) of \(Self.wholeRate(expectedFps)) fps",
                isWarning: isShowingTooFewFrames
            ))
        }
        rows.append(VideoStatsRow("Dropped", "\(droppedFrames)", isWarning: droppedFrames > 0))
        if let refreshRate {
            rows.append(VideoStatsRow(
                "Display",
                "\(Self.rate(refreshRate)) Hz" + (hasUnevenCadence ? " (uneven)" : ""),
                isWarning: hasUnevenCadence
            ))
        }
        if let avSync {
            rows.append(VideoStatsRow("A/V Sync", Self.syncLabel(avSync), isWarning: abs(avSync) > 0.1))
        }
        if let bufferedSeconds {
            rows.append(VideoStatsRow("Buffer", String(format: "%.1f s", bufferedSeconds)))
        }
        rows.append(VideoStatsRow("Rebuffered", "\(health.rebufferCount)", isWarning: health.rebufferCount > 0))
        return rows
    }

    private var scanLabel: String {
        if isDeinterlacing { return "Deinterlaced" }
        return isInterlaced ? "Interlaced" : "Progressive"
    }

    private var decoderLabel: String {
        guard let hwdec, !hwdec.isEmpty, hwdec != "no" else { return "Software" }
        return hwdec
    }

    static func codecName(_ codec: String) -> String {
        let lower = codec.lowercased()
        if lower.contains("h264") || lower.contains("avc") || lower.contains("h.264") { return "H.264" }
        if lower.contains("hevc") || lower.contains("h265") || lower.contains("h.265") { return "HEVC" }
        if lower.contains("mpeg2") || lower.contains("mpeg-2") { return "MPEG-2" }
        if lower.contains("vp9") { return "VP9" }
        if lower.contains("av1") || lower.contains("av01") { return "AV1" }
        return codec.uppercased()
    }

    static func dynamicRangeLabel(_ gamma: String) -> String {
        switch gamma.lowercased() {
        case "pq", "smpte-st2084", "smpte2084": return "HDR10 (PQ)"
        case "hlg", "arib-std-b67": return "HLG"
        case "bt.1886": return "SDR (BT.1886)"
        case "srgb": return "SDR (sRGB)"
        default: return gamma
        }
    }

    static func bitrateLabel(_ bitsPerSecond: Double) -> String {
        bitsPerSecond >= 1_000_000
            ? String(format: "%.2f Mbps", bitsPerSecond / 1_000_000)
            : String(format: "%.0f kbps", bitsPerSecond / 1_000)
    }

    /// Two decimals only when they say something: 50, 59.94, 23.98.
    static func rate(_ value: Double) -> String {
        abs(value - value.rounded()) < 0.01 ? String(format: "%.0f", value) : String(format: "%.2f", value)
    }

    /// For readings over one second, which are only good to a frame.
    private static func wholeRate(_ value: Double) -> String {
        String(format: "%.0f", value)
    }

    private static func syncLabel(_ seconds: Double) -> String {
        let milliseconds = Int((seconds * 1_000).rounded())
        return milliseconds > 0 ? "+\(milliseconds) ms" : "\(milliseconds) ms"
    }
}
