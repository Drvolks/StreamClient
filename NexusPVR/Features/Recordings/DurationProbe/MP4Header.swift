//
//  MP4Header.swift
//  PVR Client
//
//  Reads the duration out of an MP4 file's first bytes
//

import Foundation

nonisolated enum MP4Header {
    /// Walks the boxes, into the containers, up to `mvhd`. In seconds.
    static func duration(in data: Data) -> Int? {
        var offset = 0
        while let size = data.bigEndian(at: offset, length: 4), offset + 8 <= data.count {
            let body = offset + 8
            switch String(data: data[offset + 4..<body], encoding: .ascii) {
            case "mvhd":
                // Version and flags (4 bytes), then the creation and
                // modification dates, timescale and duration. Version 1
                // stores everything but the timescale in 8 bytes.
                let width = data.bigEndian(at: body, length: 1) == 0 ? 4 : 8
                let timescaleOffset = body + 4 + 2 * width
                guard let timescale = data.bigEndian(at: timescaleOffset, length: 4), timescale > 0,
                      let ticks = data.bigEndian(at: timescaleOffset + 4, length: width) else { return nil }
                return Int(exactly: ticks / timescale)
            case "moov", "trak", "mdia":
                offset = body
            default:
                guard size == 0 || size >= 8 else { return nil }
                offset += size == 0 ? data.count - offset : Int(size)
            }
        }
        return nil
    }
}
