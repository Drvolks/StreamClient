//
//  Int64+FileSize.swift
//  PVR Client
//
//  A file size as text
//

import Foundation

nonisolated extension Int64 {
    /// "2.4 GB"; nil for nothing.
    var fileSizeText: String? {
        self > 0 ? ByteCountFormatter.string(fromByteCount: self, countStyle: .file) : nil
    }
}
