//
//  MPVPlayerSurface.swift
//  nextpvr-apple-client
//
//  The view or view controller mpv draws into, as `PlayerView` uses it
//

import AVFoundation

@MainActor
protocol MPVPlayerSurface: AnyObject {
    /// The player this surface was set up with, nil once it is gone.
    var player: MPVPlayerCore? { get }
    /// Drops the frames still queued from before a seek.
    func flushDisplay()
    func videoStats() async -> VideoStats?
    func cleanup()
}

extension MPVPlayerSurface {
    func seek(seconds: Int) {
        player?.seek(seconds: seconds)
        flushDisplay()
    }

    func seekTo(position: Double) {
        player?.seekTo(position: position)
        flushDisplay()
    }
}

extension AVSampleBufferDisplayLayer {
    /// The pixelbuffer VO delivers frames at the coded resolution, and only
    /// those decoded in hardware carry sample-aspect metadata: anamorphic
    /// streams decoded in software would render squeezed if the layer simply
    /// fit the pixel grid. Size the layer to mpv's display aspect and let the
    /// frames fill it instead (#152). Falls back to plain aspect-fit while the
    /// aspect is still unknown.
    func fit(displayAspect: Double?, in bounds: CGRect) {
        videoGravity = displayAspect == nil ? .resizeAspect : .resize
        frame = displayAspect.map { VideoAspectCorrection.fittedRect(displayAspect: $0, in: bounds) } ?? bounds
    }
}
