//
//  MKVHeader.swift
//  PVR Client
//
//  Reads the duration out of an MKV or WebM file's first bytes
//

import Foundation

nonisolated enum MKVHeader {
    /// Walks the EBML elements up to the Segment Info's duration. In seconds.
    static func duration(in data: Data) -> Int? {
        var offset = 0
        var nanosecondsPerTick: UInt64 = 1_000_000

        /// The variable-size integer at `offset`: its first byte's leading
        /// zeros give its length. An element id keeps that length marker.
        func readInteger(keepingMarker: Bool) -> UInt64? {
            guard let first = data.bigEndian(at: offset, length: 1), first != 0 else { return nil }
            let length = UInt8(first).leadingZeroBitCount + 1
            guard let value = data.bigEndian(at: offset, length: length) else { return nil }
            offset += length
            return keepingMarker ? value : value & (1 << UInt64(7 * length) - 1)
        }

        while offset < data.count - 2 {
            guard let id = readInteger(keepingMarker: true),
                  let size = readInteger(keepingMarker: false) else { return nil }
            let length = Int(size)
            let isWhole = offset + length <= data.count
            switch id {
            case 0x1A45DFA3, 0x18538067, 0x1549A966:
                continue  // EBML header, Segment, Segment Info: look inside.
            case 0x2AD7B1 where isWhole:
                nanosecondsPerTick = data.bigEndian(at: offset, length: length) ?? nanosecondsPerTick
            case 0x4489 where isWhole:
                if let ticks = float(in: data, at: offset, length: length) {
                    let seconds = ticks * Double(nanosecondsPerTick) / 1_000_000_000
                    return seconds.isFinite ? Int(seconds) : nil
                }
            default:
                break
            }
            // Look inside an element that goes on past the data.
            if isWhole { offset += length }
        }
        return nil
    }

    private static func float(in data: Data, at offset: Int, length: Int) -> Double? {
        guard let bits = data.bigEndian(at: offset, length: length) else { return nil }
        return switch length {
        case 4: Double(Float(bitPattern: UInt32(bits)))
        case 8: Double(bitPattern: bits)
        default: nil
        }
    }
}
