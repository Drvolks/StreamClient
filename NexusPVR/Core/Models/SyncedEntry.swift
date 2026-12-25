//
//  SyncedEntry.swift
//  PVR Client
//
//  One item of a store that is merged between devices
//

import Foundation

nonisolated protocol SyncedEntry: Codable, Equatable, Sendable {
    var updatedAt: Date { get }
    /// Whether a full store drops this entry before any other.
    var isExpendable: Bool { get }
    /// Which of two entries for the same item to keep when merging devices.
    /// Every device must pick the same winner, so ties are broken too.
    func supersedes(_ other: Self) -> Bool
}

nonisolated extension SyncedEntry {
    var isExpendable: Bool { false }
}
