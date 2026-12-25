//
//  Array+Channel.swift
//  PVR Client
//
//  Searching channels
//

import Foundation

nonisolated extension Array where Element == Channel {
    /// The channels whose name or number holds `query`; every one when empty.
    func matching(_ query: String) -> [Channel] {
        guard !query.isEmpty else { return self }
        let query = query.lowercased()
        return filter { $0.name.lowercased().contains(query) || String($0.number).contains(query) }
    }
}
