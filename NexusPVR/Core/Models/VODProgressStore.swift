//
//  VODProgressStore.swift
//  DispatcherPVR
//
//  Playback positions for VOD, keyed by the movie's or episode's uuid (#17).
//  Dispatcharr stores none, so they are kept here and synced between this
//  user's devices through iCloud Key-Value Storage (#183).
//

import Foundation

nonisolated struct VODProgressStore: ServerSyncedStore {
    /// Includes cleared items, kept at position 0 so that "mark as unwatched"
    /// reaches the other devices instead of being undone by their copy.
    var entries: [String: VODProgress] = [:]

    static let storageKey = "VODProgress_Dispatcharr"

    /// Only the app's own defaults are mirrored to iCloud — not a scratch
    /// suite, and not demo mode's made-up library.
    static func syncsWithCloud(_ defaults: UserDefaults) -> Bool {
        defaults === UserDefaults.standard && UserPreferences.demoStore == nil
    }

    /// nil for an item that was never played or has been cleared.
    subscript(uuid: String) -> VODProgress? {
        guard let progress = entries[uuid], progress.position > 0 else { return nil }
        return progress
    }

    /// Records a position. Near the end counts as watched; a few seconds in
    /// is ignored, so an accidental play doesn't mark an item as started.
    mutating func record(uuid: String, position: Int, duration: Int, at date: Date = Date()) {
        guard !uuid.isEmpty, position > 10 else { return }
        let watched = duration > 0 && position > duration - 30
        entries[uuid] = VODProgress(
            position: watched ? duration : position,
            duration: duration,
            updatedAt: date.wholeMilliseconds
        )
        prune()
    }

    mutating func clear(uuid: String, at date: Date = Date()) {
        guard let existing = entries[uuid] else { return }
        entries[uuid] = VODProgress(position: 0, duration: existing.duration, updatedAt: date.wholeMilliseconds)
    }
}
