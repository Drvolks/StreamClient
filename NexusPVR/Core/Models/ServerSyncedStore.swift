//
//  ServerSyncedStore.swift
//  DispatcherPVR
//
//  What `DispatcharrPositionSync` needs from a store to keep a copy of it in
//  Dispatcharr's per-user app data: the playback positions (#199) and the
//  topic keywords.
//

import Foundation

nonisolated protocol ServerSyncedStore: Codable, Equatable, Sendable {
    associatedtype Entry: SyncedEntry
    init()
    var entries: [String: Entry] { get set }
    /// Key in the user defaults and in iCloud.
    static var storageKey: String { get }
    /// Set once the values from before this store were imported; nil when
    /// there never were any.
    static var legacyImportedKey: String? { get }
    /// Posted when an entry was saved on this device (not merged in from
    /// elsewhere), so the server copy gets the change.
    static var didSaveNotification: Notification.Name { get }
    /// Adds the values from before this store, for items it doesn't know yet.
    mutating func importLegacy(from defaults: UserDefaults)
    /// Whether a copy kept in `defaults` is mirrored to iCloud.
    static func syncsWithCloud(_ defaults: UserDefaults) -> Bool
}

nonisolated extension ServerSyncedStore {
    /// Oldest entries are dropped past this. At roughly 60 bytes each a store
    /// stays far below the 1 MB iCloud KVS limit, in a single key.
    static var maxEntries: Int { 500 }
    static var legacyImportedKey: String? { nil }
    static var didSaveNotification: Notification.Name { .playbackPositionSaved }
    private static var ubiquitousStore: NSUbiquitousKeyValueStore { .default }

    mutating func importLegacy(from defaults: UserDefaults) {}

    /// Only the app's own defaults are mirrored, not a scratch suite.
    static func syncsWithCloud(_ defaults: UserDefaults) -> Bool { defaults === UserDefaults.standard }

    var entryCount: Int { entries.count }

    // MARK: - Merging

    /// Takes the newer entry per item from `other`.
    mutating func merge(_ other: Self) {
        entries.merge(other.entries) { ours, theirs in theirs.supersedes(ours) ? theirs : ours }
        prune()
    }

    mutating func prune() {
        keepNewest(Self.maxEntries)
    }

    /// Drops expendable entries, then the oldest ones, so at most `count` remain.
    mutating func keepNewest(_ count: Int) {
        guard entries.count > count else { return }
        let dropFirst = entries.sorted {
            if $0.value.isExpendable != $1.value.isExpendable { return $0.value.isExpendable }
            if $0.value.updatedAt != $1.value.updatedAt { return $0.value.updatedAt < $1.value.updatedAt }
            // Keys break timestamp ties so every device drops the same entries.
            return $0.key < $1.key
        }
        for (key, _) in dropFirst.prefix(entries.count - max(count, 0)) {
            entries.removeValue(forKey: key)
        }
    }

    // MARK: - Persistence

    var encoded: Data? { try? JSONEncoder().encode(self) }

    static func decode(_ data: Data?) -> Self? {
        data.flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    /// Saves locally, and publishes to iCloud when `defaults` is the app's
    /// own. `announcing` tells the server sync (#199) an entry changed here;
    /// it is false for entries that came from the server in the first place.
    func save(to defaults: UserDefaults = .standard, announcing: Bool = true) {
        guard let encoded else { return }
        defaults.set(encoded, forKey: Self.storageKey)
        guard Self.syncsWithCloud(defaults) else { return }
        Self.ubiquitousStore.set(encoded, forKey: Self.storageKey)
        if announcing {
            NotificationCenter.default.post(name: Self.didSaveNotification, object: nil)
        }
    }

    /// The local copy, merged with the iCloud copy when `defaults` is the
    /// app's own.
    static func load(from defaults: UserDefaults = .standard) -> Self {
        load(from: defaults, cloudData: syncsWithCloud(defaults) ? ubiquitousStore.data(forKey: storageKey) : nil)
    }

    /// Local copy merged with `cloudData`, written back locally. The first
    /// call also imports the values from before this store.
    static func load(from defaults: UserDefaults, cloudData: Data?) -> Self {
        load(from: defaults, cloudData: cloudData) { $0.importLegacy(from: defaults) }
    }

    static func load(from defaults: UserDefaults, cloudData: Data?, importingLegacy: (inout Self) -> Void) -> Self {
        let local = decode(defaults.data(forKey: storageKey)) ?? Self()
        var store = local
        if let legacyImportedKey, !defaults.bool(forKey: legacyImportedKey) {
            importingLegacy(&store)
            defaults.set(true, forKey: legacyImportedKey)
        }
        if let cloud = decode(cloudData) {
            store.merge(cloud)
        }
        if store != local, let encoded = store.encoded {
            defaults.set(encoded, forKey: storageKey)
        }
        return store
    }

    // MARK: - Sync

    /// Merges the iCloud copy into the local one. `localChanged` tells the
    /// caller another device's entries arrived; `cloudIsBehind` that this
    /// device holds entries iCloud lacks (saved offline, imported from the
    /// legacy keys, or overwritten by a device that hadn't seen them yet).
    static func reconcile(
        defaults: UserDefaults = .standard, cloudData: Data?
    ) -> (store: Self, localChanged: Bool, cloudIsBehind: Bool) {
        let before = decode(defaults.data(forKey: storageKey)) ?? Self()
        let store = load(from: defaults, cloudData: cloudData)
        return (store, store != before, store != decode(cloudData) ?? Self())
    }

    /// Call once at launch. Brings the two copies in line, then keeps doing
    /// so whenever another device publishes, calling `onChange` when that
    /// changed something here.
    static func startObservingSync(onChange: @escaping @Sendable () -> Void) {
        syncWithCloud()
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: ubiquitousStore, queue: .main
        ) { notification in
            let changedKeys = notification.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String]
            guard changedKeys?.contains(storageKey) ?? true else { return }
            if syncWithCloud() { onChange() }
        }
    }

    @discardableResult
    private static func syncWithCloud() -> Bool {
        let result = reconcile(cloudData: ubiquitousStore.data(forKey: storageKey))
        if result.cloudIsBehind, let encoded = result.store.encoded {
            ubiquitousStore.set(encoded, forKey: storageKey)
        }
        return result.localChanged
    }
}
