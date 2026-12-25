//
//  Data+BigEndian.swift
//  PVR Client
//
//  Reads the big-endian integers of binary media headers
//

import Foundation

nonisolated extension Data {
    /// The unsigned integer stored in the `length` bytes at `offset`, most
    /// significant byte first; nil when they run past the end.
    func bigEndian(at offset: Int, length: Int) -> UInt64? {
        guard offset >= 0, (0...8).contains(length), offset + length <= count else { return nil }
        let start = startIndex + offset
        return self[start..<start + length].reduce(0) { $0 << 8 | UInt64($1) }
    }
}
