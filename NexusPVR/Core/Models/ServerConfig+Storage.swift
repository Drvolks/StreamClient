//
//  ServerConfig+Storage.swift
//  PVR Client
//
//  Where the server config is kept: iCloud, this device and the App Group
//

import Foundation

nonisolated extension ServerConfig {
    private static let storageKey = "ServerConfig"
    private static let unlinkedKey = "ServerConfigUnlinkedAt"
    private static var ubiquitousStore: NSUbiquitousKeyValueStore { .default }
    private static var appGroup: UserDefaults? { UserDefaults(suiteName: appGroupSuite) }

    static let appGroupSuite: String = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String ?? ""

    private static func decode(_ data: Data?) -> ServerConfig? {
        guard let data, let config = try? JSONDecoder().decode(ServerConfig.self, from: data),
              config.isConfigured else { return nil }
        return config
    }

    static func load() -> ServerConfig {
        let defaults = UserDefaults.standard
        let local = decode(defaults.data(forKey: storageKey))
        if let cloud = decode(ubiquitousStore.data(forKey: storageKey)) {
            // Keep this device's SSID when adopting synced addresses/mode.
            let restored = cloud.restoringDeviceRouting(from: local)
            if let data = try? JSONEncoder().encode(restored) { defaults.set(data, forKey: storageKey) }
            return restored
        }
        guard let config = local ?? legacyConfig() else { return .default }
        // Migrate to iCloud
        config.save()
        return config
    }

    /// The separate keys of the first versions, removed once read.
    private static func legacyConfig() -> ServerConfig? {
        let defaults = UserDefaults.standard
        guard let host = defaults.string(forKey: "nextpvr_host")?.nonEmpty else { return nil }
        let port = defaults.integer(forKey: "nextpvr_port")
        defer { ["host", "port", "pin", "use_https"].forEach { defaults.removeObject(forKey: "nextpvr_\($0)") } }
        return ServerConfig(
            host: host,
            port: port == 0 ? nil : port,
            pin: defaults.string(forKey: "nextpvr_pin") ?? "",
            useHTTPS: defaults.bool(forKey: "nextpvr_use_https")
        )
    }

    /// Addresses and mode sync; the Wi-Fi name remains on this device.
    var cloudSyncedConfig: ServerConfig {
        var synced = self
        synced.customHostWiFiSSID = ""
        return synced
    }

    func restoringDeviceRouting(from local: ServerConfig?) -> ServerConfig {
        var restored = cloudSyncedConfig
        if let local, hasSameServer(as: local) {
            restored.customHostWiFiSSID = local.customHostWiFiSSID
        }
        return restored
    }

    func save() {
        if let data = try? JSONEncoder().encode(cloudSyncedConfig) {
            Self.ubiquitousStore.set(data, forKey: Self.storageKey)
            Self.ubiquitousStore.synchronize()
        }
        saveLocally()
        UserDefaults.standard.removeObject(forKey: Self.unlinkedKey)
    }

    /// Mirrors the config to the local stores without republishing it to iCloud.
    /// Launch uses this so a device holding a stale copy (or one that read the
    /// iCloud store before it finished syncing) can't overwrite a newer config
    /// saved on another device.
    func saveLocally() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
        // For the Top Shelf extension
        Self.appGroup?.set(data, forKey: Self.storageKey)
    }

    static func clear() {
        ubiquitousStore.removeObject(forKey: storageKey)
        ubiquitousStore.synchronize()
        UserDefaults.standard.removeObject(forKey: storageKey)
        appGroup?.removeObject(forKey: storageKey)
        // Remember that the user unlinked on purpose. The iCloud delete can
        // take a while to propagate — and another device may still be holding
        // the old config — so without this the setup screen re-adopts the very
        // config that was just removed.
        UserDefaults.standard.set(Date(), forKey: unlinkedKey)
    }

    /// True when the user unlinked and hasn't saved a new config since. While
    /// set, a config arriving from iCloud must not be adopted automatically.
    static var wasExplicitlyUnlinked: Bool {
        UserDefaults.standard.object(forKey: unlinkedKey) != nil
    }

    /// Load config from App Group UserDefaults (for use by extensions)
    static func loadFromAppGroup() -> ServerConfig {
        decode(appGroup?.data(forKey: storageKey)) ?? ServerConfig()
    }
}
