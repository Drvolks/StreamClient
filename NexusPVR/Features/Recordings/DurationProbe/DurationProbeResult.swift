//
//  DurationProbeResult.swift
//  PVR Client
//
//  What reading a recording's file said about its duration
//

import Foundation

nonisolated enum DurationProbeResult: Sendable {
    /// The file plays for this many seconds.
    case detected(Int)
    /// The file was read, but its timestamps make no sense.
    case unverifiable(reason: String)
    /// Not enough could be read to say anything.
    case inconclusive(reason: String)
}
