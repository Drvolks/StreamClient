//
//  DispatcharrOutputProfile+Settings.swift
//  PVR Client
//
//  The Output Profile setting (#161)
//

import Foundation

nonisolated extension DispatcharrOutputProfile {
    /// Original, then what the server offers. A saved profile it doesn't offer
    /// (deleted, or the list couldn't be read) stays listed as unavailable, so
    /// the user can see what falls back to the original.
    static func choices(selected: Int?, available: [DispatcharrOutputProfile]?) -> [(label: String, value: Int?)] {
        var choices: [(label: String, value: Int?)] = [("Original", nil)]
        choices += (available ?? []).map { ($0.name, $0.id) }
        if let selected, !choices.contains(where: { $0.value == selected }) {
            choices.append(("Profile #\(selected) (unavailable)", selected))
        }
        return choices
    }

    static func summary(selected: Int?, available: [DispatcharrOutputProfile]?) -> String {
        guard let selected else {
            return "Streams live TV exactly as Dispatcharr delivers it, with no extra "
                + "server-side processing. Applies to the next channel you play."
        }
        guard let available else {
            return "This server didn't return its output profiles — it may be an older "
                + "Dispatcharr, or this account may lack API access. Live TV plays the "
                + "original stream until a profile can be verified."
        }
        return available.contains { $0.id == selected }
            ? "Dispatcharr runs this profile's FFmpeg step on live TV before sending it "
                + "to this device, trading server CPU for a client-friendly stream. "
                + "Applies to the next channel you play."
            : "This profile is no longer active on the server. Live TV plays the "
                + "original stream until you pick another."
    }
}
