//
//  StallDetectorTests.swift
//  NexusPVRTests
//

import Testing
@testable import NextPVR

struct StallDetectorTests {
    @Test("Three updates without moving are a stall, and moving again ends it")
    func stallsAndRecovers() {
        var detector = StallDetector()
        detector.update(position: 10)
        for _ in 0..<2 {
            detector.update(position: 10.05)
            #expect(!detector.isStalled)
        }
        detector.update(position: 10.05)
        #expect(detector.isStalled)
        detector.update(position: 10.5)
        #expect(!detector.isStalled)
    }

    @Test("Jumping back counts as moving")
    func jumpsBack() {
        var detector = StallDetector()
        detector.update(position: 10)
        for _ in 0..<3 { detector.update(position: 10) }
        detector.update(position: 5)
        #expect(!detector.isStalled)
    }

    @Test("Standing still while paused is no stall")
    func paused() {
        var detector = StallDetector()
        for _ in 0..<4 { detector.update(position: 10) }
        #expect(detector.isStalled)
        detector.update(position: nil)
        #expect(!detector.isStalled)
        detector.update(position: 10)
        #expect(!detector.isStalled)
    }
}
