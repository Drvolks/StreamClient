//
//  SharedHelpersTests.swift
//  NexusPVRTests
//
//  The small formatting and conversion helpers used across the app
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct SharedHelpersTests {
    @Test("Parts are joined with dots, without the empty ones")
    func dotted() {
        #expect(["ABC", nil, "", "45 min"].dotted == "ABC · 45 min")
        #expect([nil, ""].dotted == nil)
    }

    @Test("Nouns follow their count", arguments: [(0, "0 programs"), (1, "1 program"), (2, "2 programs")])
    func counted(count: Int, expected: String) {
        #expect(count.counted("program") == expected)
    }

    @Test("Positions read like a clock", arguments: [
        (0, "0:00"), (309.9, "5:09"), (3909, "1:05:09"), (-1, "0:00"), (.nan, "0:00"), (.infinity, "0:00")
    ])
    func clockText(seconds: Double, expected: String) {
        #expect(seconds.clockText == expected)
    }

    @Test("Blank texts count as missing")
    func blankTexts() {
        #expect("  a b \n".nonBlank == "a b")
        #expect(" \n".nonBlank == nil)
        #expect("".nonEmpty == nil)
        #expect(" ".nonEmpty == " ")
        #expect("a b&c".urlEncoded(.urlPathAllowed) == "a%20b&c")
    }

    @Test("Big-endian integers are read from any slice, within its end")
    func bigEndian() {
        let data = Data([0xFF, 0x01, 0x02, 0x03, 0x04]).dropFirst()
        #expect(data.bigEndian(at: 0, length: 2) == 0x0102)
        #expect(data.bigEndian(at: 1, length: 3) == 0x020304)
        #expect(data.bigEndian(at: 3, length: 2) == nil)
        #expect(data.bigEndian(at: -1, length: 2) == nil)
        #expect(data.bigEndian(at: 0, length: 9) == nil)
    }

    @Test("Every element is transformed once, within the limit")
    func concurrentMap() async {
        #expect(await (1...20).concurrentMap(limit: 3) { $0 * 2 }.sorted() == (1...20).map { $0 * 2 })
        #expect(await [Int]().concurrentMap(limit: 3) { $0 }.isEmpty)
    }

    @Test("Only 2xx answers are successes", arguments: [(200, true), (299, true), (304, false), (404, false)])
    func httpSuccess(status: Int, expected: Bool) throws {
        let url = try #require(URL(string: "http://example.com"))
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Retry-After": "3"])
        #expect(response?.isHTTPSuccess == expected)
        #expect(response?.header("retry-after") == "3")
    }

    @Test("The log describes the video on one line")
    func videoSummary() {
        let video = MPVVideoInfo(codec: "h264", width: 1920, height: 1080, hwdec: "no", audioChannels: "Stereo")
        #expect(video.summary == "1920x1080 · h264 · swdec · Stereo")
        #expect(MPVVideoInfo(codec: "hevc", hwdec: "videotoolbox").summary == "hevc · hwdec: videotoolbox")
    }

    @Test("Holding the remote scrubs faster and faster", arguments: [(1, 1), (8, 2), (16, 4), (28, 8), (99, 8)])
    func holdMultiplier(tick: Int, expected: Int) {
        #expect(PlayerRemoteCommand.holdMultiplier(tick: tick) == expected)
    }
}
