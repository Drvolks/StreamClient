//
//  ServerConfig.swift
//  PVR Client
//
//  Address and credentials of the server, synced via iCloud
//

import Foundation

nonisolated struct ServerConfig: Codable, Hashable, Identifiable {
    var host = ""
    var port: Int?
    var pin = ""
    var username = ""
    var password = ""
    var apiKey = ""
    var useHTTPS = false
    /// Optional second address for the same server, typically its public URL
    /// (#165). Empty when unset. Applied according to `customHostMode` on iOS and
    /// macOS. Apple TV uses it only when the mode is `.always`: it has no
    /// cellular, and the mode syncs from the other devices, where "On Cellular"
    /// means the TV at home should keep the server address.
    var customHost = ""
    var customHostMode: CustomHostMode = .cellularOnly
    /// Device-local SSID. Match UTF-8 bytes exactly: case and whitespace are significant.
    var customHostWiFiSSID = ""

    var id: Self { self }

    static var `default`: ServerConfig {
        ServerConfig(port: Brand.defaultPort, pin: Brand.defaultPIN)
    }

    var isConfigured: Bool { !host.isEmpty || isDemoMode }

    var isDemoMode: Bool {
        host.lowercased() == "demo"
            || (username.lowercased() == "demo" && password == "demo")
            || apiKey.lowercased() == "demo"
    }

    /// True for the local Node.js Dispatcharr fixture used by screenshot and
    /// integration testing. Unlike the built-in offline demo mode, this
    /// fixture exposes the REST endpoints exercised by the client.
    var isMockServer: Bool {
        ["demo", "localhost", "127.0.0.1"].contains(host.nonBlank?.lowercased()) && effectivePort == 9191 && !useHTTPS
    }

    /// Without the credentials of the sign-in method that isn't used.
    func withCredentials(usingApiKey: Bool) -> ServerConfig {
        var config = self
        if usingApiKey {
            config.username = ""
            config.password = ""
        } else {
            config.apiKey = ""
        }
        return config
    }

    // MARK: - Address

    private var scheme: String { useHTTPS ? "https" : "http" }

    var effectivePort: Int { port ?? ServerAddress.defaultPort(scheme) }

    /// A scheme or a port typed in the host field wins over the separate ones.
    /// The host and path are percent-encoded so that a stray space doesn't
    /// make `URL(string:)` return nil downstream.
    var baseURL: String {
        let address = ServerAddress(host)
        let scheme = address.scheme ?? scheme
        let port = address.port ?? port ?? ServerAddress.defaultPort(scheme)
        return "\(scheme)://\(address.host.urlEncoded(.urlHostAllowed))"
            + (port == ServerAddress.defaultPort(scheme) ? "" : ":\(port)")
            + address.path.urlEncoded(.urlPathAllowed)
    }

    /// Display string for the server address (e.g. "192.168.1.100" or "192.168.1.100:8866")
    var displayAddress: String {
        port.map { "\(host):\($0)" } ?? host
    }

    /// The whole address as one string, for the setup form.
    var editableURL: String {
        guard let host = host.nonBlank, ServerAddress(host).scheme == nil else { return host.nonBlank ?? "" }
        let port = effectivePort == ServerAddress.defaultPort(scheme) ? "" : ":\(effectivePort)"
        return "\(scheme)://\(host)\(port)"
    }

    // MARK: - Custom Host (#165)

    /// True when a custom host has been entered.
    var hasCustomHost: Bool { customHost.nonBlank != nil }

    /// Base URL of the custom host, parsed the same way as `host`. Nil when unset.
    var customHostBaseURL: String? {
        hasCustomHost ? ServerConfig(host: customHost, useHTTPS: useHTTPS).baseURL : nil
    }

    /// Whether requests should go through the custom host right now.
    ///
    /// - Parameter onExpensiveNetwork: the current path is cellular or a personal
    ///   hotspot (`NetworkPathReporting.isExpensive`).
    func usesCustomHost(onExpensiveNetwork: Bool, currentWiFiSSID: String? = nil) -> Bool {
        guard hasCustomHost else { return false }
        #if os(tvOS)
        return customHostMode == .always
        #else
        switch customHostMode {
        case .always: return true
        case .cellularOnly: return onExpensiveNetwork
        case .outsideWiFiNetwork:
            guard !customHostWiFiSSID.isEmpty, let currentWiFiSSID else { return true }
            return !customHostWiFiSSID.utf8.elementsEqual(currentWiFiSSID.utf8)
        }
        #endif
    }

    /// The base URL every request and playback URL is built from: the custom
    /// host when `usesCustomHost(onExpensiveNetwork:)` holds, else `baseURL`.
    func activeBaseURL(onExpensiveNetwork: Bool, currentWiFiSSID: String? = nil) -> String {
        guard usesCustomHost(onExpensiveNetwork: onExpensiveNetwork, currentWiFiSSID: currentWiFiSSID),
              let custom = customHostBaseURL else { return baseURL }
        return custom
    }

    /// Reroutes absolute URLs returned by this server (recordings and artwork).
    /// Third-party/CDN URLs remain as supplied. Preserve query credentials and
    /// the path relative to either configured address, including reverse proxies.
    func routedServerURL(_ url: URL, activeBaseURL: String) -> URL {
        guard hasCustomHost,
              let original = URLComponents(url: url, resolvingAgainstBaseURL: true),
              var target = URLComponents(string: activeBaseURL) else { return url }
        for address in [baseURL, customHostBaseURL].compactMap({ $0 }) {
            guard let source = URLComponents(string: address),
                  original.scheme == source.scheme,
                  original.host == source.host,
                  original.port ?? ServerAddress.defaultPort(original.scheme)
                    == source.port ?? ServerAddress.defaultPort(source.scheme) else { continue }
            let prefix = source.percentEncodedPath
            let path = original.percentEncodedPath
            guard prefix.isEmpty || path == prefix || path.hasPrefix(prefix + "/") else { continue }
            target.percentEncodedPath += String(path.dropFirst(prefix.count))
            target.percentEncodedQuery = original.percentEncodedQuery
            target.percentEncodedFragment = original.percentEncodedFragment
            return target.url ?? url
        }
        return url
    }

    /// This config without the custom host settings: which server and
    /// credentials it points at. Code that resets the session or reloads data
    /// when "the server changed" must compare this, not the whole config —
    /// editing the custom host only reroutes requests.
    var serverIdentity: ServerConfig {
        var identity = self
        identity.customHost = ""
        identity.customHostMode = .cellularOnly
        identity.customHostWiFiSSID = ""
        return identity
    }

    /// True when both configs point at the same server with the same
    /// credentials, differing at most in the custom host settings. Such a change
    /// only reroutes requests, so the session can be kept.
    func hasSameServer(as other: ServerConfig) -> Bool {
        serverIdentity == other.serverIdentity
    }

    /// Validates a custom host typed in Settings. Returns nil when it's usable —
    /// empty (clears the custom host) or an address with a hostname and an
    /// http/https scheme, if one was typed — otherwise a message for the user.
    static func customHostValidationError(_ input: String) -> String? {
        guard let input = input.nonBlank else { return nil }
        if input.contains(" ") { return "The custom host can't contain spaces." }
        let address = ServerAddress(input)
        if address.scheme == nil, input.contains("://") {
            return "The custom host must start with http:// or https://."
        }
        if address.host.contains(":") || !(1...65535).contains(address.port ?? 1) {
            return "The custom host's port must be a number between 1 and 65535."
        }
        guard !address.host.isEmpty, URL(string: ServerConfig(host: input).baseURL)?.host != nil else {
            return "Enter a valid address, e.g. https://pvr.example.com."
        }
        return nil
    }
}

nonisolated extension ServerConfig {
    /// A field missing from what an earlier version saved keeps its default.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        try saved.update(&host, forKey: .host)
        try saved.update(&port, forKey: .port)
        if port == 0 { port = nil }
        try saved.update(&pin, forKey: .pin)
        try saved.update(&username, forKey: .username)
        try saved.update(&password, forKey: .password)
        try saved.update(&apiKey, forKey: .apiKey)
        try saved.update(&useHTTPS, forKey: .useHTTPS)
        try saved.update(&customHost, forKey: .customHost)
        try saved.update(&customHostWiFiSSID, forKey: .customHostWiFiSSID)
        // A newer version may have saved a mode this one doesn't know.
        try? saved.update(&customHostMode, forKey: .customHostMode)
    }
}
