//
//  WiFiCustomHostConfigTests.swift
//  NexusPVRTests
//
//  The custom host away from one Wi-Fi network
//

import Foundation
import Testing
@testable import NextPVR

struct WiFiCustomHostConfigTests {
    private func config(ssid: String = "My Home Wi-Fi") -> ServerConfig {
        var config = ServerConfig(host: "http://192.168.1.50:8866", pin: "1234", useHTTPS: false)
        config.customHost = "https://pvr.example.com"
        config.customHostMode = .outsideWiFiNetwork
        config.customHostWiFiSSID = ssid
        return config
    }

    @Test("Only an exact SSID match uses the primary address", arguments: [
        "My Home Wi-Fi", "my home wi-fi", " My Home Wi-Fi", "My Home Wi-Fi ", "Other Wi-Fi", ""
    ])
    func matching(ssid: String) {
        let config = config()
        #if os(tvOS)
        let expected = config.baseURL
        #else
        let expected = ssid == "My Home Wi-Fi" ? config.baseURL : "https://pvr.example.com"
        #endif
        // Cost never changes the SSID decision (including a matching hotspot).
        for expensive in [false, true] {
            #expect(config.activeBaseURL(onExpensiveNetwork: expensive, currentWiFiSSID: ssid) == expected)
        }
    }

    @Test("Unknown networks and unset SSIDs fall back to the custom host")
    func unavailableSSID() {
        let configured = config()
        let empty = config(ssid: "")
        #if os(tvOS)
        #expect(configured.activeBaseURL(onExpensiveNetwork: false) == configured.baseURL)
        #expect(empty.activeBaseURL(onExpensiveNetwork: false, currentWiFiSSID: "My Home Wi-Fi") == empty.baseURL)
        #else
        #expect(configured.activeBaseURL(onExpensiveNetwork: false) == "https://pvr.example.com")
        #expect(empty.activeBaseURL(onExpensiveNetwork: false, currentWiFiSSID: "My Home Wi-Fi") == "https://pvr.example.com")
        #endif
        var noCustomHost = configured
        noCustomHost.customHost = ""
        #expect(noCustomHost.activeBaseURL(onExpensiveNetwork: true) == noCustomHost.baseURL)
    }

    @Test("SSID comparison does not normalize Unicode or strip whitespace")
    func exactBytes() {
        let config = config(ssid: " Café ")
        #expect(config.usesCustomHost(onExpensiveNetwork: false, currentWiFiSSID: " Café ") == false)
        #if !os(tvOS)
        #expect(config.usesCustomHost(onExpensiveNetwork: false, currentWiFiSSID: " Café") == true)
        #expect(config.usesCustomHost(onExpensiveNetwork: false, currentWiFiSSID: " Cafe\u{301} ") == true)
        #endif
    }

    @Test("Wi-Fi settings persist locally and do not change server identity")
    func localRoundTrip() throws {
        let original = config()
        let decoded = try JSONDecoder().decode(ServerConfig.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
        #expect(decoded.customHostWiFiSSID == "My Home Wi-Fi")
        #expect(original.hasSameServer(as: config(ssid: "Another Wi-Fi")))
        #expect(original.serverIdentity.customHostWiFiSSID.isEmpty)
    }

    @Test("Cloud sync omits SSIDs and restores only this device's matching server preference")
    func cloudSync() throws {
        let local = config()
        let synced = try JSONDecoder().decode(ServerConfig.self, from: JSONEncoder().encode(local.cloudSyncedConfig))
        #expect(synced.customHostWiFiSSID.isEmpty)
        #expect(synced.customHostMode == .outsideWiFiNetwork)
        #expect(synced.restoringDeviceRouting(from: local).customHostWiFiSSID == "My Home Wi-Fi")
        #expect(synced.restoringDeviceRouting(from: nil).customHostWiFiSSID.isEmpty)
        var otherServer = local
        otherServer.host = "other.example.com"
        #expect(synced.restoringDeviceRouting(from: otherServer).customHostWiFiSSID.isEmpty)
    }

    @Test("Absolute server-owned recording/artwork URLs follow the selected route")
    func absoluteServerURLs() throws {
        var config = config()
        config.host = "http://192.168.1.50:8866/pvr"
        config.customHost = "https://pvr.example.com/remote"
        let customBaseURL = try #require(config.customHostBaseURL)
        let local = try #require(URL(string: "http://192.168.1.50:8866/pvr/recordings/42?token=secret#video"))
        let remote = try #require(URL(string: "https://pvr.example.com:443/remote/recordings/42?token=secret#video"))
        #expect(config.routedServerURL(local, activeBaseURL: customBaseURL).absoluteString
            == "https://pvr.example.com/remote/recordings/42?token=secret#video")
        #expect(config.routedServerURL(remote, activeBaseURL: config.baseURL).absoluteString
            == "http://192.168.1.50:8866/pvr/recordings/42?token=secret#video")
        for string in ["https://cdn.example.com/artwork.png", "https://pvr.example.com/remote-other/artwork.png"] {
            let external = try #require(URL(string: string))
            #expect(config.routedServerURL(external, activeBaseURL: config.baseURL) == external)
        }
    }

    @Test("Apple TV uses the custom host only when set to Always", arguments: CustomHostMode.allCases)
    func appleTVUsesOnlyAlways(mode: CustomHostMode) throws {
        var config = ServerConfig(host: "192.168.1.50", pin: "1234", useHTTPS: false)
        config.customHost = "https://pvr.example.com"
        config.customHostMode = mode
        let custom = try #require(config.customHostBaseURL)
        #if os(tvOS)
        let expected = mode == .always ? custom : config.baseURL
        for expensive in [false, true] {
            for ssid in [nil, "Home"] as [String?] {
                #expect(config.activeBaseURL(onExpensiveNetwork: expensive, currentWiFiSSID: ssid) == expected)
            }
        }
        #else
        if mode == .always {
            #expect(config.activeBaseURL(onExpensiveNetwork: false) == custom)
        }
        #endif
    }

    @Test("Existing custom host configurations decode without an SSID", arguments: ["cellularOnly", "always"])
    func legacyCustomHost(mode: String) throws {
        let json = """
        {"host":"192.168.1.50","pin":"1234","useHTTPS":false,"customHost":"https://pvr.example.com","customHostMode":"\(mode)"}
        """
        let decoded = try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8))
        #expect(decoded.customHostWiFiSSID.isEmpty)
        #expect(decoded.customHostMode.rawValue == mode)
    }
}
