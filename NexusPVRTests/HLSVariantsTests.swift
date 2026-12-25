//
//  HLSVariantsTests.swift
//  NexusPVRTests
//
//  Which variant of a live HLS stream plays first
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct HLSVariantsTests {
    private let master = URL(string: "http://example.com/live/index.m3u8")!

    private func order(_ lines: String...) -> [String] {
        HLSVariants.ordered(in: (["#EXTM3U"] + lines).joined(separator: "\n"), at: master).map(\.lastPathComponent)
    }

    @Test("The best H.264 variant under the safe bitrate comes first, then from the lowest up")
    func h264() {
        #expect(order(
            #"#EXT-X-STREAM-INF:BANDWIDTH=6000000,CODECS="avc1.640028,mp4a.40.2""#, "high.m3u8",
            #"#EXT-X-STREAM-INF:BANDWIDTH=1000000,CODECS="avc1.640028,mp4a.40.2""#, "low.m3u8",
            #"#EXT-X-STREAM-INF:BANDWIDTH=2400000,CODECS="avc1.640028,mp4a.40.2""#, "mid.m3u8",
            #"#EXT-X-STREAM-INF:BANDWIDTH=900000,CODECS="hvc1.2""#, "hevc.m3u8"
        ) == ["mid.m3u8", "low.m3u8", "high.m3u8"])
    }

    @Test("Without H.264 every variant is kept, unknown bitrates last")
    func otherCodecs() {
        #expect(order(
            "#EXT-X-STREAM-INF:PROGRAM-ID=1", "unknown.m3u8",
            #"#EXT-X-STREAM-INF:BANDWIDTH=100,CODECS="hvc1.2""#, "hevc.m3u8",
            "#EXT-X-STREAM-INF:BANDWIDTH=3000000", "# comment", "big.m3u8",
            "#EXT-X-STREAM-INF:BANDWIDTH=1000000", "small.m3u8", "small.m3u8"
        ) == ["small.m3u8", "big.m3u8", "unknown.m3u8", "hevc.m3u8"])
    }

    @Test("The primary mirror drops the backup suffix")
    func primaryMirror() throws {
        let backup = try #require(URL(string: "http://example.com/feed-b/a-b/index.m3u8?x=1"))
        #expect(HLSVariants.primaryMirror(of: backup)?.absoluteString == "http://example.com/feed/a/index.m3u8?x=1")
        #expect(HLSVariants.primaryMirror(of: master) == master)
    }
}
