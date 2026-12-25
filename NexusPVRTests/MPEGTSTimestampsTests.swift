//
//  MPEGTSTimestampsTests.swift
//  NexusPVRTests
//
//  Tests for reading the timestamps of an MPEG-TS chunk (188-byte packets
//  that contain a PES header with a PTS) and for the recording durations
//  worked out from them.
//

import Testing
import Foundation
@testable import NextPVR

struct MPEGTSTimestampsTests {

    private let video = 0x0100
    private let audio = 0x0200
    /// An hour, in 90 kHz ticks.
    private let hour: UInt64 = 324_000_000

    /// Build a 188-byte MPEG-TS packet carrying a PES start with the given PTS
    /// on the given PID. Stream id is 0xE0 (video) by default. The packet has
    /// PUSI=1, AFC=01 (payload only), and no adaptation field.
    private func tsPacket(pid: Int, pts: UInt64, streamId: UInt8 = 0xE0) -> [UInt8] {
        var packet = [UInt8](repeating: 0xFF, count: 188)
        packet[0] = 0x47

        // PUSI bit + upper 5 bits of PID
        packet[1] = 0x40 | UInt8((pid >> 8) & 0x1F)
        // Lower 8 bits of PID
        packet[2] = UInt8(pid & 0xFF)
        // AFC = 01 (payload only) + continuity counter 0
        packet[3] = 0x10

        // PES header starts at byte 4
        packet[4] = 0x00  // start code prefix
        packet[5] = 0x00
        packet[6] = 0x01
        packet[7] = streamId
        packet[8] = 0x00  // packet length (unused)
        packet[9] = 0x00
        packet[10] = 0x80 // flags1 (marker bits)
        packet[11] = 0x80 // flags2: PTS present
        packet[12] = 0x05 // PES header data length (PTS is 5 bytes)

        packet.replaceSubrange(13..<18, with: encoded(pts))
        return packet
    }

    /// The 33 bits over 5 bytes, each group followed by a marker bit:
    /// `0010 [P32…P30] 1`, `[P29…P22]`, `[P21…P15] 1`, `[P14…P7]`, `[P6…P0] 1`.
    private func encoded(_ pts: UInt64) -> [UInt8] {
        [
            UInt8(((pts >> 30) & 0x07) << 1) | 0x21, UInt8((pts >> 22) & 0xFF), UInt8((pts >> 15) & 0x7F) << 1 | 0x01,
            UInt8((pts >> 7) & 0xFF), UInt8(pts & 0x7F) << 1 | 0x01
        ]
    }

    /// Two packets with a sync byte and nothing else.
    private var packetsWithoutTimestamp: Data {
        Data(([0x47] + [UInt8](repeating: 0, count: 187)) + ([0x47] + [UInt8](repeating: 0, count: 187)))
    }

    // MARK: - Reading

    @Test("A timestamp is read at any offset, but not past the end", arguments: [0, 90_000, 180_000, (1 << 33) - 1] as [UInt64])
    func timestamp(pts: UInt64) {
        #expect(MPEGTSTimestamps.timestamp(in: Data(encoded(pts)), at: 0) == pts)
        #expect(MPEGTSTimestamps.timestamp(in: Data([0xFF, 0xFF, 0xFF] + encoded(pts)), at: 3) == pts)
        #expect(MPEGTSTimestamps.timestamp(in: Data(encoded(pts)), at: 1) == nil)
        #expect(MPEGTSTimestamps.timestamp(in: Data(encoded(pts).dropLast()), at: 0) == nil)
    }

    @Test("The log says what a chunk holds")
    func summary() {
        #expect(MPEGTSTimestamps.summary(of: Data()) == "empty")
        #expect(MPEGTSTimestamps.summary(of: Data(repeating: 0xFF, count: 200)).hasPrefix("no-sync"))
        let summary = MPEGTSTimestamps.summary(of: packetsWithoutTimestamp)
        #expect(["sync=0", "packets=2", "ptsPackets=0"].allSatisfy(summary.contains))
    }

    @Test("Reads every stream's timestamps in stream order")
    func samplesInOrder() {
        let data = Data(tsPacket(pid: video, pts: 100) + tsPacket(pid: audio, pts: 200) + tsPacket(pid: video, pts: 300))
        let samples = MPEGTSTimestamps.samples(in: data)
        #expect(samples.map(\.pid) == [video, audio, video])
        #expect(samples.map(\.pts) == [100, 200, 300])
    }

    @Test("Finds the first packet of a chunk that starts in the middle of one")
    func resynchronizes() {
        let data = Data([UInt8](repeating: 0, count: 50) + tsPacket(pid: video, pts: 9_000_000))
        #expect(MPEGTSTimestamps.samples(in: data).map(\.pts) == [9_000_000])
    }

    @Test("Ignores packets with no timestamp, and streams that aren't audio or video")
    func ignoresOthers() {
        #expect(MPEGTSTimestamps.samples(in: packetsWithoutTimestamp).isEmpty)
        #expect(MPEGTSTimestamps.samples(in: Data(tsPacket(pid: video, pts: 1, streamId: 0xBD))).isEmpty)
        #expect(MPEGTSTimestamps.samples(in: Data()).isEmpty)
    }

    // MARK: - Duration

    @Test("Of several gaps, the closest to the expected duration wins", arguments: [
        ([0], [324_000_000], 3_600), ([0], [5_400_000, 324_000_000], 3_600),
        ([], [90_000], nil), ([0], [], nil), ([1_000_000], [1_000_000], nil)
    ] as [([UInt64], [UInt64], Int?)])
    func closestGap(heads: [UInt64], tails: [UInt64], expected: Int?) {
        #expect(MPEGTSTimestamps.duration(from: heads, to: tails, expected: 3_600) == expected)
    }

    @Test("Lasts from the first timestamp to the last one of the same stream")
    func sameStream() {
        #expect(MPEGTSTimestamps.duration(
            head: [(video, 0), (audio, 0)],
            tail: [(video, hour), (audio, 2 * hour)],
            expected: 3_600
        ) == 3_600)
    }

    @Test("Uses another stream's last timestamp when the first stream is gone")
    func otherStreamAtTheEnd() {
        #expect(MPEGTSTimestamps.duration(head: [(video, 0)], tail: [(audio, hour)], expected: 3_600) == 3_600)
    }

    @Test("Follows the 33-bit clock past its wrap")
    func wraps() {
        let start = (UInt64(1) << 33) - hour / 2
        #expect(MPEGTSTimestamps.duration(head: [(video, start)], tail: [(video, hour / 2)], expected: 3_600) == 3_600)
    }

    @Test("A clock that went backward falls back on the most plausible gap")
    func discontinuity() {
        #expect(MPEGTSTimestamps.duration(
            head: [(video, 2 * hour), (video, 0)],
            tail: [(video, hour), (video, 10)],
            expected: 3_600
        ) == 3_600)
    }

    @Test("Has no duration without timestamps, or with only absurd ones")
    func noDuration() {
        #expect(MPEGTSTimestamps.duration(head: [], tail: [(video, hour)], expected: 3_600) == nil)
        #expect(MPEGTSTimestamps.duration(head: [(video, 0)], tail: [], expected: 3_600) == nil)
        #expect(MPEGTSTimestamps.duration(head: [(video, hour)], tail: [(video, hour)], expected: 3_600) == nil)
    }

    @Test("Across streams, keeps the best gap of a stream found at both ends")
    func acrossStreams() {
        #expect(MPEGTSTimestamps.durationAcrossStreams(
            head: [(video, 0), (audio, 0)], tail: [(video, hour), (audio, hour + 90_000_000)], expected: 3_600
        ) == 3_600)
        #expect(MPEGTSTimestamps.durationAcrossStreams(
            head: [(video, 0)], tail: [(audio, hour)], expected: 3_600
        ) == nil)
        #expect(MPEGTSTimestamps.durationAcrossStreams(head: [], tail: [(video, 0)], expected: 3_600) == nil)
    }
}
