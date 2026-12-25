//
//  ServerSetupTests.swift
//  NexusPVRTests
//
//  Start screen, server form and local network addresses
//

import Foundation
import Testing
@testable import NextPVR

@MainActor
struct ServerSetupTests {
    // MARK: - Start screen

    @Test("Every neighbor is probed and the servers that answer are listed")
    func scan() async {
        let hosts = (1...120).map { "10.0.0.\($0)" }
        let model = SetupViewModel(candidates: { hosts }) { config in
            { host in
                host.hasSuffix("7") && host.count == 8 ? DiscoveredServer(host: host, needsCredentials: config.pin != "1234") : nil
            }
        }
        model.credentials.pin = "1234"
        await model.scan()
        #expect(model.servers.map(\.host) == ["10.0.0.7"])
        #expect(model.servers.first?.needsCredentials == false)
        #expect(model.hasScanned && !model.isScanning)
        let config = model.config(for: model.servers[0])
        #expect(config.host == "10.0.0.7" && config.port == Brand.defaultPort && config.pin == "1234")
    }

    @Test("The demo PIN offers the demo server; a blank one can't be used")
    func demoServer() async {
        let model = SetupViewModel(candidates: { [] })
        model.credentials.pin = "demo"
        await model.scan()
        #expect(model.servers.map(\.name) == ["Demo Server"])
        #expect(model.canScan)
        model.credentials.pin = " "
        #expect(!model.canScan)
    }

    // MARK: - Local network

    @Test("Neighbors leave this device out and stop at 1,023 addresses")
    func neighbors() {
        let address: UInt32 = 0xC0A8_0105 // 192.168.1.5
        let small = LocalNetworkAddress.neighbors(of: address, mask: 0xFFFF_FFF8)
        #expect(small == ["192.168.1.1", "192.168.1.2", "192.168.1.3", "192.168.1.4", "192.168.1.6", "192.168.1.7"])
        #expect(LocalNetworkAddress.neighbors(of: address, mask: 0xFFFF_0000).count == 1022)
        #expect(LocalNetworkAddress.neighbors(of: address, mask: .max).isEmpty)
    }

    // MARK: - Server form

    private func model(_ url: String) -> ServerConfigViewModel {
        let model = ServerConfigViewModel(config: ServerConfig(host: "old", port: 8866, pin: "0000"))
        model.url = url
        return model
    }

    @Test("The form shows the whole address and saves it in the host")
    func savesAddress() async {
        #expect(ServerConfigViewModel(config: ServerConfig(host: "old", port: 8866)).url == "http://old:8866")
        let client = FakePVRClient()
        var saved: ServerConfig?
        let model = model(" https://pvr.example.com/tv ")
        #expect(await model.save(client: client) { saved = $0 })
        #expect(saved == ServerConfig(host: "https://pvr.example.com/tv", pin: "0000", useHTTPS: true))
        #expect(client.config == saved && client.signIns == 1)
    }

    @Test("A failed connection keeps the corrected address")
    func failedConnection() async {
        let client = FakePVRClient()
        client.signInErrors = [PVRClientError.apiError("Unreachable")]
        var saved: ServerConfig?
        let model = model("10.0.0.9")
        #expect(await model.save(client: client) { saved = $0 } == false)
        #expect(model.error == "Unreachable" && !model.isConnecting)
        #expect(saved?.host == "10.0.0.9")
    }

    @Test("Nothing is saved without an address")
    func emptyAddress() async {
        let client = FakePVRClient()
        let model = model("  ")
        #expect(!model.canSave)
        #expect(await model.save(client: client) { _ in Issue.record("Saved") } == false)
        #expect(client.signIns == 0)
    }
}
