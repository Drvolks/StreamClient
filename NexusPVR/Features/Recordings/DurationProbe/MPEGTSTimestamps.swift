//
//  MPEGTSTimestamps.swift
//  PVR Client
//
//  Reads the presentation timestamps of an MPEG-TS chunk, and works out
//  how long a recording is from those of its first and last bytes
//

import Foundation

nonisolated enum MPEGTSTimestamps {
    /// A timestamp (in 90 kHz ticks) and the stream it belongs to.
    typealias Sample = (pid: Int, pts: UInt64)

    private static let packetSize = 188
    private static let ticksPerSecond: UInt64 = 90_000
    /// A timestamp has 33 bits, then starts over.
    private static let wrap: UInt64 = 1 << 33

    // MARK: - Reading

    /// The timestamps of the audio and video packets, in stream order.
    static func samples(in data: Data) -> [Sample] {
        packets(in: data).compactMap { packet in
            // A packet that starts a payload; skip its adaptation field.
            guard data[packet + 1] & 0x40 != 0, data[packet + 3] & 0x10 != 0 else { return nil }
            let hasAdaptation = data[packet + 3] & 0x20 != 0
            let payload = packet + 4 + (hasAdaptation ? 1 + Int(data[packet + 4]) : 0)
            // 0xC0–0xDF is audio, 0xE0–0xEF video.
            guard payload + 14 <= data.count,
                  data.bigEndian(at: payload, length: 3) == 1,
                  (0xC0...0xEF).contains(data[payload + 3]),
                  data[payload + 7] & 0x80 != 0,
                  let pts = timestamp(in: data, at: payload + 9) else { return nil }
            return (Int(data[packet + 1] & 0x1F) << 8 | Int(data[packet + 2]), pts)
        }
    }

    /// The 33-bit timestamp spread over the 5 bytes at `offset`, between
    /// marker bits.
    static func timestamp(in data: Data, at offset: Int) -> UInt64? {
        data.bigEndian(at: offset, length: 5).map {
            ($0 >> 33 & 0x07) << 30 | ($0 >> 17 & 0x7FFF) << 15 | $0 >> 1 & 0x7FFF
        }
    }

    /// What a chunk looks like, for the log.
    static func summary(of data: Data) -> String {
        guard !data.isEmpty else { return "empty" }
        let packets = packets(in: data)
        guard let first = packets.first else { return "no-sync bytes=\(data.count)" }
        return "sync=\(first) packets=\(packets.count) ptsPackets=\(samples(in: data).count)"
    }

    /// Offsets of the packets, resynchronizing on the next sync byte.
    private static func packets(in data: Data) -> [Int] {
        var packets: [Int] = []
        var offset = 0
        while offset + packetSize <= data.count {
            guard data[offset] == 0x47 else { offset += 1; continue }
            packets.append(offset)
            offset += packetSize
        }
        return packets
    }

    // MARK: - Duration

    /// Seconds between the first timestamp of `head` (the start of the file)
    /// and the last one of `tail` (its end). When the clock went backward in
    /// between, the plausible gap closest to `expected`, if there is one.
    static func duration(head: [Sample], tail: [Sample], expected: Int) -> Int? {
        guard let first = head.first else { return nil }
        let sameStream = tail.filter { $0.pid == first.pid }
        guard let last = sameStream.last ?? tail.last else { return nil }
        if last.pts > first.pts { return Int((last.pts - first.pts) / ticksPerSecond) }
        return duration(
            from: head.filter { $0.pid == first.pid }.map(\.pts), to: sameStream.map(\.pts), expected: expected
        )
            ?? sameStream.last.flatMap { plausibleGaps(from: first.pts, to: $0.pts, expected: expected).first }
            ?? durationAcrossStreams(head: head, tail: tail, expected: expected)
    }

    /// The gap between any of `starts` and any of `ends` closest to
    /// `expected` seconds; nil when even that one is too far off.
    static func duration(from starts: [UInt64], to ends: [UInt64], expected: Int) -> Int? {
        var best: Int?
        for start in starts {
            for end in ends {
                for gap in plausibleGaps(from: start, to: end, expected: expected)
                where best.map({ abs(gap - expected) < abs($0 - expected) }) ?? true {
                    best = gap
                }
            }
        }
        guard let best, abs(best - expected) <= max(expected / 2, 1_200) else { return nil }
        return best
    }

    /// The same, from the first and last timestamps of each stream found in
    /// both `head` and `tail`.
    static func durationAcrossStreams(head: [Sample], tail: [Sample], expected: Int) -> Int? {
        let firsts = Dictionary(head.map { ($0.pid, $0.pts) }, uniquingKeysWith: { first, _ in first })
        let lasts = Dictionary(tail.map { ($0.pid, $0.pts) }, uniquingKeysWith: { _, last in last })
        return firsts
            .compactMap { pid, first in lasts[pid].flatMap { duration(from: [first], to: [$0], expected: expected) } }
            .min { abs($0 - expected) < abs($1 - expected) }
    }

    /// Seconds from `start` to `end`, with and without a wrap in between,
    /// leaving out what no recording of `expected` seconds could last.
    private static func plausibleGaps(from start: UInt64, to end: UInt64, expected: Int) -> [Int] {
        [end, end + wrap].compactMap { end in
            guard end > start else { return nil }
            let seconds = Int((end - start) / ticksPerSecond)
            return seconds > 0 && seconds <= max(expected * 6, expected + 10_800) ? seconds : nil
        }
    }
}
