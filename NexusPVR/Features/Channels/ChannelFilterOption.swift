//
//  ChannelFilterOption.swift
//  PVR Client
//
//  A group or a profile to pick, or every one of them
//

import Foundation

struct ChannelFilterOption: Identifiable {
    let name: String
    /// Nil for "All Groups" or "All Profiles".
    let value: Int?

    var id: String { value.map(String.init) ?? "all" }
}
