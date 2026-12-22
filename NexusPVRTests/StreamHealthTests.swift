//
//  StreamHealthTests.swift
//  NexusPVRTests
//
//  Which mpv events count against the stream in the Video panel.
//

import Testing
import Foundation
@testable import NextPVR

struct StreamHealthTests {
    private func damage(_ health: inout StreamHealth, at now: TimeInterval) {
        health.logged(level: "error", prefix: "ffmpeg/video", text: "h264: error while decoding MB 12 40", at: now)
    }

    @Test("Joining a live stream or seeking doesn't count, playing does")
    func countsOnlyWhilePlaying() {
        var health = StreamHealth()
        health.streamOpened()
        damage(&health, at: 9)
        health.bufferingStarted(at: 9)
        health.playbackStarted(at: 10)
        // mpv delivers what came before the start just after it.
        damage(&health, at: 10.2)
        health.bufferingStarted(at: 10.2)
        #expect(health.errorCount == 0)
        #expect(health.rebufferCount == 0)

        damage(&health, at: 20)
        health.bufferingStarted(at: 20)
        #expect(health.errorCount == 1)
        #expect(health.rebufferCount == 1)

        health.seekStarted()
        damage(&health, at: 30)
        health.bufferingStarted(at: 30)
        #expect(health.errorCount == 1)
        #expect(health.rebufferCount == 1)
    }

    @Test("Another stream starts from zero")
    func resets() {
        var health = StreamHealth()
        health.playbackStarted(at: 0)
        damage(&health, at: 5)
        #expect(health.errorCount == 1)
        health.streamOpened()
        #expect(health == StreamHealth())
    }

    @Test("Only messages about damaged data are stream errors", arguments: [
        ("error", "ffmpeg/video", "h264: concealing 120 DC errors", true),
        ("warn", "ffmpeg/video", "h264: something minor", false),
        ("warn", "ffmpeg/demuxer", "mpegts: Packet corrupt (stream = 0, dts = 123)", true),
        ("warn", "ffmpeg/demuxer", "mpegts: PES packet size mismatch", false),
        ("warn", "cplayer", "Invalid video timestamp: 10.0 -> 14.2", true),
        ("error", "ffmpeg/audio", "aac: channel element not allocated", false),
        ("info", "ffmpeg/demuxer", "corrupt", false),
        ("error", "ffmpeg", "https: HTTP error 503", false),
    ])
    func classification(level: String, prefix: String, text: String, isError: Bool) {
        #expect(StreamHealth.isStreamError(level: level, prefix: prefix, text: text) == isError)
    }
}
