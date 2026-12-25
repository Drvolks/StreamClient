//
//  StreamQuality.swift
//  PVR Client
//
//  Live TV quality asked of a NextPVR server (Settings > Playback)
//

import Foundation

/// `.original` streams the tuner's transport stream untouched; every other
/// case asks NextPVR to transcode via `channel.transcode.initiate`, trading
/// server CPU for bandwidth.
///
/// The raw values are the resolutions Kodi's `pvr.nextpvr` addon offers, in the
/// same order: they are the profile names NextPVR servers ship with.
nonisolated enum StreamQuality: String, CaseIterable, Codable {
    case original = "Original"
    case p1080 = "1080"
    case p720 = "720"
    case p576 = "576"
    case p504 = "504"
    case p480 = "480"
    case p360 = "360"
    case p240 = "240"
    case p144 = "144"

    /// The profile asked for: NextPVR names its stock ones `720p`, `480p`. Nil
    /// for `.original`, which never transcodes.
    var profileName: String? { self == .original ? nil : "\(rawValue)p" }

    var label: String { profileName ?? rawValue }

    var summary: String {
        switch self {
        case .original:
            "Streams the broadcast untouched at full bitrate. No load on the server, "
                + "and the only option that supports pausing and seeking live TV."
        case .p1080, .p720:
            "The server re-encodes live TV to \(label), cutting bandwidth at the "
                + "cost of CPU. Needs a server fast enough to transcode in real time."
        default:
            "The server re-encodes live TV to \(label) — a large bandwidth saving "
                + "for constrained connections. Pause and seek are unavailable while transcoding."
        }
    }
}
