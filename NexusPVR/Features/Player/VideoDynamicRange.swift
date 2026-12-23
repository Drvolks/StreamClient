//
//  VideoDynamicRange.swift
//  nextpvr-apple-client
//
//  SDR or HDR, from the transfer function mpv reports.
//

import Foundation

nonisolated enum VideoDynamicRange: String, Equatable, Sendable {
    case sdr = "SDR"
    case pq = "HDR10"
    case hlg = "HLG"

    /// - Parameter gamma: mpv's `video-params/gamma`.
    init(gamma: String) {
        switch gamma.lowercased() {
        case "pq", "smpte-st2084", "smpte2084": self = .pq
        case "hlg", "arib-std-b67": self = .hlg
        default: self = .sdr
        }
    }
}
