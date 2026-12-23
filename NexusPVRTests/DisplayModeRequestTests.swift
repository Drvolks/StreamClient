//
//  DisplayModeRequestTests.swift
//  NexusPVRTests
//
//  The display mode asked of the Apple TV for a video.
//

import Testing
@testable import NextPVR

struct DisplayModeRequestTests {
    @Test("SDR asks for a rate its frames divide evenly", arguments: [
        (50.0, 50.0),
        (25, 50),
        (24, 24),
        (30, 60),
        (60, 60),
        (24_000.0 / 1_001, 24_000.0 / 1_001),
        (30_000.0 / 1_001, 60_000.0 / 1_001),
        (60_000.0 / 1_001, 60_000.0 / 1_001),
    ] as [(Double, Double)])
    func sdrRate(fps: Double, expected: Double) throws {
        let request = try #require(DisplayModeRequest(gamma: "bt.1886", fps: fps, height: 1080))
        #expect(request.dynamicRange == .sdr)
        #expect(abs(request.refreshRate - expected) < 0.0001)

        var stats = VideoStats()
        stats.containerFps = fps
        stats.refreshRate = request.refreshRate
        #expect(!stats.hasUnevenCadence)
    }

    @Test("A deinterlaced channel gets the rate of its fields")
    func deinterlaced() throws {
        let request = try #require(DisplayModeRequest(gamma: "bt.1886", fps: 25, height: 1080))
        var stats = VideoStats()
        stats.containerFps = 25
        stats.isDeinterlacing = true
        #expect(stats.expectedFps == request.refreshRate)
    }

    @Test("A rate slightly off is taken for the standard one")
    func snapsToStandardRate() {
        #expect(DisplayModeRequest(gamma: "bt.1886", fps: 49.98, height: 1080)
            == DisplayModeRequest(gamma: "bt.1886", fps: 50, height: 1080))
    }

    @Test("SDR without a believable rate keeps the usual mode", arguments: [0, -1, 9, 15, 100, 90_000, .nan, .infinity] as [Double])
    func implausibleRate(fps: Double) {
        #expect(DisplayModeRequest(gamma: "bt.1886", fps: fps, height: 1080) == nil)
    }

    @Test("HDR is asked for even when the rate is unknown")
    func hdr() throws {
        let pq = try #require(DisplayModeRequest(gamma: "pq", fps: 0, height: nil))
        #expect(pq.dynamicRange == .pq)
        #expect(pq.refreshRate == 0)
        #expect(pq.width == 3840)
        #expect(pq.label == "HDR10")

        let hlg = try #require(DisplayModeRequest(gamma: "hlg", fps: 25, height: 2160))
        #expect(hlg.dynamicRange == .hlg)
        #expect(hlg.refreshRate == 25)
    }

    @Test("Another size at the same rate is the same mode")
    func sameMode() throws {
        let hd = try #require(DisplayModeRequest(gamma: "bt.1886", fps: 50, height: 720))
        #expect(hd.isSameMode(as: DisplayModeRequest(gamma: "bt.1886", fps: 25, height: 1080)))
        #expect(!hd.isSameMode(as: DisplayModeRequest(gamma: "bt.1886", fps: 60, height: 720)))
        #expect(!hd.isSameMode(as: DisplayModeRequest(gamma: "hlg", fps: 50, height: 720)))
        #expect(!hd.isSameMode(as: nil))
    }

    @Test("The log names the mode")
    func label() {
        #expect(DisplayModeRequest(gamma: "bt.1886", fps: 50, height: 1080)?.label == "50 Hz SDR")
        #expect(DisplayModeRequest(gamma: "srgb", fps: 60_000.0 / 1_001, height: 720)?.label == "59.94 Hz SDR")
    }
}
