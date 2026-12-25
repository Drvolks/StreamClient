//
//  DeinterlaceMode.swift
//  PVR Client
//
//  How the player removes interlacing (#142)
//

import Foundation

nonisolated enum DeinterlaceMode: String, CaseIterable, Codable {
    case off = "Off"
    case auto = "Auto"
    case on = "On"

    var label: String {
        switch self {
        case .off: "Off"
        case .auto: "Automatic"
        case .on: "Always On"
        }
    }

    /// Value of mpv's `deinterlace` option. `auto` only touches streams flagged
    /// as interlaced; `yes` is for broadcasts with missing or wrong flags.
    var mpvValue: String {
        switch self {
        case .off: "no"
        case .auto: "auto"
        case .on: "yes"
        }
    }

    var summary: String {
        switch self {
        case .off: "Interlaced broadcasts (1080i50, 576i50) may show combing during motion."
        case .auto: "Deinterlaces only streams flagged as interlaced; progressive channels are untouched."
        case .on: "Always deinterlaces. Use only if interlaced channels are not detected automatically."
        }
    }
}
