//
//  RecordingPositionStore.swift
//  DispatcherPVR
//
//  Resume positions for Dispatcharr recordings, synced between devices
//  through iCloud Key-Value Storage (#183). Dispatcharr stores no playback
//  position, so without this each device only knows what it played itself.
//

import Foundation

nonisolated struct RecordingPositionStore: ServerSyncedStore {
    var entries: [String: RecordingPosition] = [:]

    static let storageKey = "RecordingPositions_Dispatcharr"
    /// Where positions lived before they were synced, one key per recording.
    static let legacyKeyPrefix = "recording_position_"
    static let legacyImportedKey: String? = "RecordingPositionsLegacyImported"
    /// Timestamp given to imported legacy positions: they have no date of
    /// their own, and must lose to anything saved since.
    static let legacyDate = Date(timeIntervalSince1970: 0)

    subscript(recordingId: Int) -> RecordingPosition? { entries[String(recordingId)] }

    /// The position to resume from, nil when there is none (never played, or
    /// reset to the beginning).
    func resumePosition(for recordingId: Int) -> Int? {
        guard let position = self[recordingId]?.position, position > 0 else { return nil }
        return position
    }

    mutating func set(recordingId: Int, position: Int, at date: Date = Date()) {
        entries[String(recordingId)] = RecordingPosition(position: max(0, position), updatedAt: date.wholeMilliseconds)
        prune()
    }

    /// Adds the positions saved under the old per-recording keys, for
    /// recordings the store doesn't know yet. The old keys are left in place.
    mutating func importLegacy(from defaults: UserDefaults) {
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix(Self.legacyKeyPrefix) {
            let id = String(key.dropFirst(Self.legacyKeyPrefix.count))
            guard Int(id) != nil, entries[id] == nil,
                  let position = value as? Int, position > 0 else { continue }
            entries[id] = RecordingPosition(position: position, updatedAt: Self.legacyDate)
        }
        prune()
    }
}
