//
//  MediaHeaderTests.swift
//  NexusPVRTests
//
//  The recording duration read from the headers of MP4 and MKV files
//

import Foundation
import Testing
@testable import NextPVR

struct MediaHeaderTests {
    /// Most significant byte first.
    private func bytes(_ value: some FixedWidthInteger) -> [UInt8] {
        withUnsafeBytes(of: value.bigEndian, Array.init)
    }

    // MARK: - MP4

    private func box(_ name: String, _ body: [UInt8]) -> [UInt8] {
        bytes(UInt32(8 + body.count)) + Array(name.utf8) + body
    }

    /// The version and flags, two dates, the timescale, the duration, then
    /// what the parser doesn't read. Version 1 has longer dates and duration.
    private func mvhd(version: UInt8 = 0, timescale: UInt32 = 1000, duration: UInt64) -> [UInt8] {
        let width = version == 0 ? 4 : 8
        let padding = [UInt8](repeating: 0, count: 80)
        return box("mvhd", [version, 0, 0, 0] + padding.prefix(2 * width) + bytes(timescale) + bytes(duration).suffix(width) + padding)
    }

    @Test("MP4: reads both versions of the box, in whole seconds, wherever it is")
    func mp4() {
        #expect(MP4Header.duration(in: Data(mvhd(duration: 60_000))) == 60)
        #expect(MP4Header.duration(in: Data(mvhd(duration: 30_500))) == 30)
        #expect(MP4Header.duration(in: Data(mvhd(version: 1, duration: 3_000_000))) == 3000)
        #expect(MP4Header.duration(in: Data(box("free", [1, 2]) + box("moov", mvhd(duration: 45_000)))) == 45)
    }

    @Test("MP4: no duration without the box or its timescale")
    func mp4WithoutDuration() {
        #expect(MP4Header.duration(in: Data()) == nil)
        #expect(MP4Header.duration(in: Data(box("free", [UInt8](repeating: 0, count: 8)))) == nil)
        #expect(MP4Header.duration(in: Data(mvhd(timescale: 0, duration: 1000))) == nil)
    }

    // MARK: - MKV

    /// The id, the length on one byte (marked by its top bit), and the body.
    private func element(_ id: [UInt8], _ body: [UInt8]) -> [UInt8] {
        id + [0x80 | UInt8(body.count)] + body
    }

    @Test("MKV: the duration is in units of the timestamp scale")
    func mkv() {
        let milliseconds = element([0x2A, 0xD7, 0xB1], bytes(UInt32(1_000_000)))
        let duration = element([0x44, 0x89], bytes(Double(10_000).bitPattern))
        #expect(MKVHeader.duration(in: Data(element([0x15, 0x49, 0xA9, 0x66], milliseconds + duration))) == 10)
        #expect(MKVHeader.duration(in: Data(milliseconds)) == nil)
        #expect(MKVHeader.duration(in: Data()) == nil)
    }
}
