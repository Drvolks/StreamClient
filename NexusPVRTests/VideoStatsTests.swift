//
//  VideoStatsTests.swift
//  NexusPVRTests
//
//  The player's Video panel: shown frame rate, cadence, rows.
//

import Testing
import Foundation
@testable import NextPVR

struct VideoStatsTests {
    private func reading(frames: Int?, at time: TimeInterval, paused: Bool = false, fps: Double = 50) -> VideoStats {
        var stats = VideoStats()
        stats.codec = "h264"
        stats.containerFps = fps
        stats.timestampFps = fps
        stats.displayedFrameCount = frames
        stats.displayedFrameCountAt = time
        stats.isPaused = paused
        return stats
    }

    private func value(_ label: String, in rows: [VideoStatsRow]) -> String? {
        rows.first { $0.label == label }?.value
    }

    private func isWarning(_ label: String, in rows: [VideoStatsRow]) -> Bool? {
        rows.first { $0.label == label }?.isWarning
    }

    // MARK: - Shown frame rate

    @Test("The shown rate comes from the frames between two readings")
    func shownRate() throws {
        var stats = reading(frames: 1_100, at: 12)
        stats.updateDisplayedFps(since: reading(frames: 1_000, at: 10))
        #expect(stats.displayedFps == 50)
        #expect(!stats.isShowingTooFewFrames)
        #expect(value("Shown", in: stats.playbackRows) == "50 of 50 fps")
    }

    @Test("Missing frames are flagged, one frame of jitter is not")
    func tooFewFrames() {
        var short = reading(frames: 40, at: 1)
        short.updateDisplayedFps(since: reading(frames: 0, at: 0))
        #expect(short.isShowingTooFewFrames)
        #expect(isWarning("Shown", in: short.playbackRows) == true)

        var jitter = reading(frames: 23, at: 1, fps: 24)
        jitter.updateDisplayedFps(since: reading(frames: 0, at: 0, fps: 24))
        #expect(!jitter.isShowingTooFewFrames)
    }

    @Test("No shown rate without a comparable earlier reading")
    func noShownRate() {
        let before = reading(frames: 100, at: 1)
        for (stats, previous) in [
            (reading(frames: 150, at: 2), nil),
            (reading(frames: 150, at: 2, paused: true), before),
            (reading(frames: 150, at: 2), reading(frames: 100, at: 1, paused: true)),
            (reading(frames: 10, at: 2), before),
            (reading(frames: nil, at: 2), before),
        ] as [(VideoStats, VideoStats?)] {
            var stats = stats
            stats.updateDisplayedFps(since: previous)
            #expect(stats.displayedFps == nil)
            #expect(value("Shown", in: stats.playbackRows) == nil)
        }
    }

    // MARK: - Cadence

    @Test("Cadence is uneven when refreshes don't divide by frames", arguments: [
        (50.0, 60.0, true), (25.0, 60.0, true), (23.976, 60.0, true),
        (50.0, 50.0, false), (25.0, 50.0, false), (59.94, 60.0, false),
        (29.97, 59.94, false), (30.0, 60.0, false),
        // ProMotion adapts its rate.
        (50.0, 120.0, false),
    ])
    func cadence(fps: Double, refreshRate: Double, uneven: Bool) {
        var stats = reading(frames: nil, at: 0, fps: fps)
        stats.refreshRate = refreshRate
        #expect(stats.hasUnevenCadence == uneven)
        #expect(isWarning("Display", in: stats.playbackRows) == uneven)
    }

    @Test("Deinterlaced video is judged on its doubled rate")
    func cadenceAfterDeinterlacing() {
        var stats = reading(frames: nil, at: 0, fps: 25)
        stats.isDeinterlacing = true
        stats.timestampFps = 50
        stats.refreshRate = 50
        #expect(stats.expectedFps == 50)
        #expect(!stats.hasUnevenCadence)
        // Already announced as 50 fields per second.
        stats.containerFps = 50
        #expect(stats.expectedFps == 50)
    }

    @Test("A gap in the timestamps doesn't change the expected rate")
    func expectedRateIgnoresGaps() {
        var stats = reading(frames: nil, at: 0, fps: 30)
        stats.timestampFps = 9
        stats.refreshRate = 60
        #expect(stats.expectedFps == 30)
        #expect(!stats.hasUnevenCadence)
        stats.containerFps = nil
        stats.timestampFps = 25
        #expect(stats.expectedFps == 25)
    }

    // MARK: - Rows

    @Test("Stream rows")
    func streamRows() {
        var stats = reading(frames: nil, at: 0)
        stats.codec = "H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10"
        stats.width = 1920
        stats.height = 1080
        stats.pixelFormat = "nv12"
        stats.primaries = "bt.709"
        stats.gamma = "bt.1886"
        stats.bitrate = 7_930_000
        let rows = stats.streamRows
        #expect(value("Resolution", in: rows) == "1920×1080")
        #expect(value("Codec", in: rows) == "H.264")
        #expect(value("Frame Rate", in: rows) == "50 fps")
        #expect(value("Scan", in: rows) == "Progressive")
        #expect(value("Bitrate", in: rows) == "7.93 Mbps")
        #expect(value("Pixel Format", in: rows) == "nv12")
        #expect(value("Primaries", in: rows) == "BT.709")
        #expect(value("Dynamic Range", in: rows) == "SDR (BT.1886)")
        #expect(isWarning("Stream Errors", in: rows) == false)
    }

    @Test("Interlaced video says whether it is deinterlaced")
    func scan() {
        var stats = reading(frames: nil, at: 0)
        stats.isInterlaced = true
        #expect(value("Scan", in: stats.streamRows) == "Interlaced")
        stats.isDeinterlacing = true
        #expect(value("Scan", in: stats.streamRows) == "Deinterlaced")
    }

    @Test("Playback rows")
    func playbackRows() {
        var stats = reading(frames: nil, at: 0)
        #expect(value("Decoder", in: stats.playbackRows) == "Software")
        #expect(value("Dropped", in: stats.playbackRows) == "0")
        stats.hwdec = "videotoolbox"
        stats.droppedFrames = 3
        stats.avSync = -0.0123
        stats.bufferedSeconds = 8.25
        stats.refreshRate = 59.94
        let rows = stats.playbackRows
        #expect(value("Decoder", in: rows) == "videotoolbox")
        #expect(value("Dropped", in: rows) == "3")
        #expect(isWarning("Dropped", in: rows) == true)
        #expect(value("A/V Sync", in: rows) == "-12 ms")
        #expect(value("Display", in: rows) == "59.94 Hz (uneven)")
    }

    @Test("Codec names", arguments: [
        ("h264", "H.264"), ("HEVC (High Efficiency Video Coding)", "HEVC"),
        ("H.265 / HEVC", "HEVC"), ("MPEG-2 video", "MPEG-2"), ("mpeg2video", "MPEG-2"),
        ("Alliance for Open Media AV1", "AV1"), ("vc1", "VC1"),
    ])
    func codecNames(raw: String, name: String) {
        #expect(VideoStats.codecName(raw) == name)
    }

    @Test("Low bitrates are in kbps")
    func lowBitrate() {
        #expect(VideoStats.bitrateLabel(850_000) == "850 kbps")
    }
}
