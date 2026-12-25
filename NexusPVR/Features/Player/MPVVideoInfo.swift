//
//  MPVVideoInfo.swift
//  nextpvr-apple-client
//
//  What mpv says about the video and audio it is decoding
//

import Foundation

nonisolated struct MPVVideoInfo: Equatable, Sendable {
    var codec: String?
    var width: Int?
    var height: Int?
    var hwdec: String?
    var audioChannels: String?
    /// Color transfer function (e.g. "pq", "hlg", "bt.1886") for HDR display mode matching.
    var gamma: String?
    /// Frame rate for display mode matching.
    var fps: Double = 0

    /// One line for the event log, e.g. "1920x1080 · h264 · swdec · Stereo".
    var summary: String {
        let size = width.flatMap { width in height.map { "\(width)x\($0)" } }
        let decoder = hwdec.flatMap { $0 == "no" ? nil : "hwdec: \($0)" } ?? "swdec"
        return [size, codec, decoder, audioChannels].compactMap(\.self).joined(separator: " · ")
    }
}
