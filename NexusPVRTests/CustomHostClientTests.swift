//
//  CustomHostClientTests.swift
//  NexusPVRTests
//
//  Clients follow the network as it changes (#165)
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct CustomHostClientTests {
    private func makeClient(mode: CustomHostMode, path: FakeNetworkPath) -> NextPVRClient {
        var c = ServerConfig(host: "http://192.168.1.50:8866", pin: "1234", useHTTPS: false)
        c.customHost = "https://pvr.example.com"
        c.customHostMode = mode
        return NextPVRClient(config: c, networkPath: path)
    }

    @Test("The client re-evaluates the route on each request as the network changes")
    func clientFollowsNetworkChanges() {
        let path = FakeNetworkPath()
        let client = makeClient(mode: .cellularOnly, path: path)
        #expect(client.baseURL == "http://192.168.1.50:8866")
        path.isExpensive = true
        #if os(tvOS)
        #expect(client.baseURL == "http://192.168.1.50:8866")
        #else
        #expect(client.baseURL == "https://pvr.example.com")
        #endif
        path.isExpensive = false
        #expect(client.baseURL == "http://192.168.1.50:8866")
    }

    @Test("Low Data Mode alone does not switch to the custom host")
    func lowDataModeKeepsServerAddress() {
        let path = FakeNetworkPath()
        path.prefersReducedData = true
        let client = makeClient(mode: .cellularOnly, path: path)
        #expect(client.baseURL == "http://192.168.1.50:8866")
    }

    @Test("Changing the custom host reroutes without resetting the session state")
    func updateCustomHostKeepsServer() {
        let path = FakeNetworkPath()
        let client = makeClient(mode: .cellularOnly, path: path)
        let before = client.config
        client.updateCustomHost("https://new.example.com", mode: .always)
        #expect(client.baseURL == "https://new.example.com")
        #expect(client.config.hasSameServer(as: before))
        client.updateCustomHost("", mode: .always)
        #expect(client.baseURL == "http://192.168.1.50:8866")
    }

    @Test("Both clients re-evaluate Wi-Fi routing and previously returned URLs stay unchanged")
    func networkTransitions() throws {
        var config = ServerConfig(host: "http://192.168.1.50:8866", pin: "1234", useHTTPS: false)
        config.customHost = "https://pvr.example.com"
        config.customHostMode = .outsideWiFiNetwork
        config.customHostWiFiSSID = "Home"
        let path = FakeNetworkPath()
        let nextPVR = NextPVRClient(config: config, networkPath: path)
        let dispatcharr = DispatcherClient(config: config, networkPath: path)
        path.currentWiFiSSID = "Home"
        #expect(nextPVR.baseURL == config.baseURL)
        #expect(dispatcharr.baseURL == config.baseURL)
        let existingArtwork = try #require(nextPVR.recordingArtworkURL(recordingId: 42, fanart: false))
        for ssid in ["Other", nil, "Home"] as [String?] {
            path.currentWiFiSSID = ssid
            #if os(tvOS)
            let expected = config.baseURL
            #else
            let expected = ssid == "Home" ? config.baseURL : "https://pvr.example.com"
            #endif
            #expect(nextPVR.baseURL == expected)
            #expect(dispatcharr.baseURL == expected)
            #expect(existingArtwork.host == "192.168.1.50")
            #expect(nextPVR.recordingArtworkURL(recordingId: 42, fanart: true)?.host == URL(string: expected)?.host)
        }
        nextPVR.updateCustomHost(config.customHost, mode: .outsideWiFiNetwork, wiFiSSID: "Other")
        dispatcharr.updateCustomHost(config.customHost, mode: .outsideWiFiNetwork, wiFiSSID: "Other")
        #expect(nextPVR.config.hasSameServer(as: config))
        #expect(dispatcharr.config.hasSameServer(as: config))
        #expect(nextPVR.config.customHostWiFiSSID == "Other")
        #expect(dispatcharr.config.customHostWiFiSSID == "Other")
        #if !os(tvOS)
        #expect(nextPVR.baseURL == "https://pvr.example.com")
        #expect(dispatcharr.baseURL == "https://pvr.example.com")
        #endif
    }
}
