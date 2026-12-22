//
//  DisplayMeter.swift
//  nextpvr-apple-client
//
//  Measures what mpv can't see: the frames that reach the display layer and
//  the refresh rate of the screen.
//

import AVFoundation
import QuartzCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor
final class DisplayMeter {
    #if os(tvOS)
    private var refreshRate: Double?
    private var link: CADisplayLink?
    #endif

    /// Adds the display's side to a reading taken from mpv.
    func measure(_ stats: VideoStats, layer: AVSampleBufferDisplayLayer) async -> VideoStats {
        var stats = stats
        stats.displayedFrameCount = await Self.frameCount(of: layer)
        stats.displayedFrameCountAt = ProcessInfo.processInfo.systemUptime
        stats.refreshRate = currentRefreshRate()
        return stats
    }

    /// Only the total can be used. The layer shows each frame as soon as it
    /// gets it, and its count of dropped frames then stays at 0 even when 50
    /// of them arrive at once.
    private static func frameCount(of layer: AVSampleBufferDisplayLayer) async -> Int? {
        guard #available(iOS 17.4, tvOS 17.4, macOS 14.4, *) else { return nil }
        return await withCheckedContinuation { continuation in
            layer.sampleBufferRenderer.loadVideoPerformanceMetrics { metrics in
                continuation.resume(returning: metrics?.totalNumberOfFrames)
            }
        }
    }

    #if os(tvOS)
    /// The rate measured by the previous call: Match Frame Rate can change it
    /// at any time, and the display link only tells it at the next refresh.
    private func currentRefreshRate() -> Double? {
        if link == nil {
            link = CADisplayLink(target: self, selector: #selector(refreshed(_:)))
            link?.add(to: .main, forMode: .common)
        }
        return refreshRate
    }

    @objc private func refreshed(_ link: CADisplayLink) {
        if link.duration > 0 { refreshRate = 1 / link.duration }
        link.invalidate()
        self.link = nil
    }
    #elseif os(macOS)
    private func currentRefreshRate() -> Double? {
        guard let rate = NSScreen.main?.maximumFramesPerSecond, rate > 0 else { return nil }
        return Double(rate)
    }
    #else
    private func currentRefreshRate() -> Double? {
        Double(UIScreen.main.maximumFramesPerSecond)
    }
    #endif
}
