//
//  MPVRecordingMonitorTests.swift
//  NexusPVRTests
//

import Testing
import Foundation
@testable import NextPVR

struct MPVRecordingMonitorTests {

    @Test("Initializes estimated duration from recordingStartTime for HLS")
    func testHLSInitialDurationFromStartTime() {
        let monitor = MPVRecordingMonitor()
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        monitor.start(url: URL(string: "http://example.com/api/channels/recordings/1/hls/index.m3u8")!, startTime: twoHoursAgo)

        #expect(monitor.estimatedDuration >= 7199)
        #expect(monitor.estimatedDuration <= 7205)
    }

    @Test("Updates baseline for HLS recording incorporating elapsed time")
    func testHLSUpdateBaseline() {
        let monitor = MPVRecordingMonitor()
        let ninetyMinsAgo = Date().addingTimeInterval(-5400)
        monitor.start(url: URL(string: "http://example.com/api/channels/recordings/1/hls/index.m3u8")!, startTime: ninetyMinsAgo)

        // When mpv reports only a small 60s window:
        monitor.updateBaseline(duration: 60)

        // Estimated duration should reflect the full 5400s elapsed recording, not be clamped to 60s
        #expect(monitor.estimatedDuration >= 5399)
    }

    @Test("Stop resets monitor state")
    func testStopResetsState() {
        let monitor = MPVRecordingMonitor()
        monitor.start(url: URL(string: "http://example.com/test.m3u8")!, startTime: Date().addingTimeInterval(-3600))
        #expect(monitor.estimatedDuration > 0)

        monitor.stop()
        #expect(monitor.estimatedDuration == 0)
        #expect(monitor.currentURL == nil)
        #expect(monitor.recordingStartTime == nil)
    }
}
