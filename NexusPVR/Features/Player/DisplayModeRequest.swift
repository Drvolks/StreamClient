//
//  DisplayModeRequest.swift
//  nextpvr-apple-client
//
//  The display mode that suits a video.
//

import Foundation

/// What to ask of the Apple TV's output for the playing video, so that every
/// frame stays on screen equally long: 50 fps at 60 Hz judders.
nonisolated struct DisplayModeRequest: Equatable, Sendable {
    let dynamicRange: VideoDynamicRange
    /// In Hz; 0 when an HDR stream doesn't tell its rate.
    let refreshRate: Double
    let height: Int

    /// Nil when the video gives no reason to leave the TV's usual mode: SDR at
    /// a rate that is missing or can't be right (some streams announce their
    /// clock, such as 90000).
    ///
    /// - Parameters:
    ///   - gamma: mpv's `video-params/gamma`.
    ///   - fps: the rate the stream announces, 0 when unknown.
    init?(gamma: String, fps: Double, height: Int?) {
        dynamicRange = VideoDynamicRange(gamma: gamma)
        let rate = Self.standardRate(near: fps)
        switch dynamicRange {
        case .sdr:
            guard let rate else { return nil }
            // 25 and 30 fps are as even at twice their rate, which is also
            // what an interlaced channel needs once deinterlaced.
            refreshRate = rate > 24.5 && rate < 31 ? rate * 2 : rate
            self.height = height ?? 1080
        case .pq, .hlg:
            refreshRate = rate ?? 0
            self.height = height ?? 2160
        }
    }

    var width: Int { height * 16 / 9 }

    /// The size only describes the video: it is no reason to ask again.
    func isSameMode(as other: DisplayModeRequest?) -> Bool {
        dynamicRange == other?.dynamicRange && refreshRate == other?.refreshRate
    }

    /// For the playback log: "50 Hz SDR".
    var label: String {
        refreshRate > 0 ? "\(VideoStats.rate(refreshRate)) Hz \(dynamicRange.rawValue)" : dynamicRange.rawValue
    }

    private static let standardRates: [Double] = [
        24_000.0 / 1_001, 24, 25, 30_000.0 / 1_001, 30, 50, 60_000.0 / 1_001, 60,
    ]

    /// Streams announce rates that are slightly off (49.98, 59.9).
    private static func standardRate(near fps: Double) -> Double? {
        standardRates
            .min { abs($0 - fps) < abs($1 - fps) }
            .flatMap { abs($0 - fps) <= $0 * 0.005 ? $0 : nil }
    }
}
