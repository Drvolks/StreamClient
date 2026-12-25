//
//  TopicKeywordStore.swift
//  nextpvr-apple-client
//
//  The topic keywords, one timestamped entry per keyword, so two devices
//  editing the list at the same time both keep their changes. It is synced
//  through iCloud Key-Value Storage, and on Dispatcharr also through the
//  user's app data on the server (`DispatcharrPositionSync`), where it
//  follows the Dispatcharr user rather than the Apple ID.
//
//  This store is the source of truth. `UserPreferences.keywords` mirrors it
//  for the rest of the app and the Top Shelf extension; the preferences blob
//  is synced whole, newest wins, which would drop a keyword added on one
//  device while another saved its preferences.
//

import Foundation

nonisolated struct TopicKeywordStore: ServerSyncedStore {
    /// Keyed by `key(for:)`: one entry per keyword, whatever its case.
    var entries: [String: TopicKeyword] = [:]

    static let storageKey = "TopicKeywords"
    /// Set once the keywords from before this store were imported.
    static let legacyImportedKey: String? = "TopicKeywordsLegacyImported"
    /// Timestamp of imported keywords: they must lose to any later edit,
    /// including a removal on a device that imported them earlier.
    static let legacyDate = Date(timeIntervalSince1970: 0)
    /// Posted when the keywords were edited on this device (not merged in
    /// from elsewhere), so the server copy gets the change.
    static let didSaveNotification = Notification.Name("topicKeywordsSaved")

    static func key(for keyword: String) -> String {
        keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The topic list, in order.
    var keywords: [String] {
        entries
            .filter { !$0.value.isRemoved }
            .sorted { $0.value.order != $1.value.order ? $0.value.order < $1.value.order : $0.key < $1.key }
            .map(\.value.name)
    }

    // MARK: - Editing

    /// Makes `list` the topic list. Only the keywords that were added,
    /// removed, renamed or moved get a new timestamp, so a concurrent edit of
    /// another keyword on another device survives the merge.
    mutating func setKeywords(_ list: [String], at date: Date = Date()) {
        let date = date.wholeMilliseconds
        var seen = Set<String>()
        var order = 0
        for name in list {
            let key = Self.key(for: name)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let current = entries[key]
            if current == nil || current?.isRemoved == true || current?.name != trimmed || current?.order != order {
                entries[key] = TopicKeyword(name: trimmed, order: order, isRemoved: false, updatedAt: date)
            }
            order += 1
        }
        for (key, entry) in entries where !entry.isRemoved && !seen.contains(key) {
            entries[key] = TopicKeyword(name: entry.name, order: entry.order, isRemoved: true, updatedAt: date)
        }
        prune()
    }

    mutating func add(_ keyword: String, at date: Date = Date()) {
        setKeywords(keywords + [keyword], at: date)
    }

    mutating func remove(_ keyword: String, at date: Date = Date()) {
        let key = Self.key(for: keyword)
        setKeywords(keywords.filter { Self.key(for: $0) != key }, at: date)
    }

    /// Swaps the keyword with its neighbour `offset` places away.
    mutating func move(_ keyword: String, by offset: Int, at date: Date = Date()) {
        var list = keywords
        let key = Self.key(for: keyword)
        guard let index = list.firstIndex(where: { Self.key(for: $0) == key }),
              list.indices.contains(index + offset) else { return }
        list.swapAt(index, index + offset)
        setKeywords(list, at: date)
    }

    // MARK: - Legacy keywords

    mutating func importLegacy(from defaults: UserDefaults) {
        importLegacy(UserPreferences.storedKeywords())
    }

    /// Adds keywords saved before this store existed, for keywords it doesn't
    /// know yet. They are dated 1970 so any later edit wins.
    mutating func importLegacy(_ list: [String]) {
        for (order, name) in list.enumerated() {
            let key = Self.key(for: name)
            guard !key.isEmpty, entries[key] == nil else { continue }
            entries[key] = TopicKeyword(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                order: order, isRemoved: false, updatedAt: Self.legacyDate
            )
        }
        prune()
    }

    /// Applies one edit from the user and returns the new topic list. In demo
    /// mode the edit stays in the in-memory preferences.
    @discardableResult
    static func edit(_ change: (inout TopicKeywordStore) -> Void) -> [String] {
        if var demo = UserPreferences.demoStore {
            var store = TopicKeywordStore()
            store.setKeywords(demo.keywords)
            change(&store)
            demo.keywords = store.keywords
            UserPreferences.demoStore = demo
            return store.keywords
        }
        var store = load()
        let before = store
        change(&store)
        if store != before {
            store.save()
            // Refreshes the mirror in the preferences and the App Group.
            _ = UserPreferences.load()
        }
        return store.keywords
    }
}
