//
//  ServerConfigTests.swift
//  NexusPVRTests
//
//  Server addresses, credentials and decoding
//

import Foundation
import Testing
@testable import NextPVR

struct ServerConfigTests {
    private func config(
        host: String, port: Int? = nil, useHTTPS: Bool = false, username: String = "", password: String = "", apiKey: String = ""
    ) -> ServerConfig {
        ServerConfig(
            host: host, port: port, pin: "", username: username, password: password, apiKey: apiKey, useHTTPS: useHTTPS
        )
    }

    // MARK: - Address

    @Test("The address typed gives the base URL", arguments: [
        ("example.com", nil, false, "http://example.com"), ("example.com", nil, true, "https://example.com"),
        ("example.com", 9191, false, "http://example.com:9191"), ("example.com:9191", nil, false, "http://example.com:9191"),
        ("example.com", 80, false, "http://example.com"), ("example.com", 443, true, "https://example.com"),
        ("https://example.com", nil, false, "https://example.com"), ("http://example.com", nil, true, "http://example.com"),
        ("  example.com/  ", nil, false, "http://example.com"), ("example.com/api/v1", nil, false, "http://example.com/api/v1"),
        ("https://example.com:8443/api", nil, false, "https://example.com:8443/api"),
        ("my server", nil, false, "http://my%20server")
    ] as [(String, Int?, Bool, String)])
    func baseURL(host: String, port: Int?, useHTTPS: Bool, expected: String) {
        #expect(config(host: host, port: port, useHTTPS: useHTTPS).baseURL == expected)
    }

    @Test("ServerAddress splits what the user typed")
    func serverAddress_parts() {
        let full = ServerAddress(" HTTPS://example.com:8443/api/ ")
        #expect(full.scheme == "https" && full.host == "example.com" && full.port == 8443 && full.path == "/api")
        let bare = ServerAddress("myserver/path:80")
        #expect(bare.scheme == nil && bare.host == "myserver" && bare.port == nil && bare.path == "/path:80")
        #expect(ServerAddress("myserver:abc").host == "myserver:abc")
    }

    @Test("The address to edit has its scheme, and its port unless it is the usual one", arguments: [
        ("", nil, false, ""), ("http://example.com", nil, true, "http://example.com"),
        ("example.com", 8080, false, "http://example.com:8080"),
        ("example.com", 80, false, "http://example.com"), ("example.com", 443, true, "https://example.com")
    ] as [(String, Int?, Bool, String)])
    func editableURL(host: String, port: Int?, useHTTPS: Bool, expected: String) {
        #expect(config(host: host, port: port, useHTTPS: useHTTPS).editableURL == expected)
    }

    @Test("The port is the one set, else the scheme's; the address shown only has the former")
    func ports() {
        #expect(config(host: "x", port: 9191).effectivePort == 9191)
        #expect(config(host: "x").effectivePort == 80)
        #expect(config(host: "x", useHTTPS: true).effectivePort == 443)
        #expect(config(host: "192.168.1.100", port: 8866).displayAddress == "192.168.1.100:8866")
        #expect(config(host: "example.com").displayAddress == "example.com")
    }

    // MARK: - Credentials and demo mode

    @Test("Only the credentials in use are kept")
    func withCredentials() {
        let both = config(host: "x", username: "u", password: "p", apiKey: "k")
        #expect(both.withCredentials(usingApiKey: true) == config(host: "x", apiKey: "k"))
        #expect(both.withCredentials(usingApiKey: false) == config(host: "x", username: "u", password: "p"))
    }

    @Test("Demo mode is a host or credentials named demo")
    func isDemoMode() {
        #expect(config(host: "demo").isDemoMode)
        #expect(config(host: "DEMO").isDemoMode)
        #expect(config(host: "example.com", username: "demo", password: "demo").isDemoMode)
        #expect(config(host: "example.com", apiKey: "demo").isDemoMode)
        #expect(!config(host: "example.com", username: "user", password: "pass").isDemoMode)
    }

    @Test("A configuration needs a host, except in demo mode")
    func isConfigured() {
        #expect(config(host: "example.com").isConfigured)
        #expect(config(host: "", username: "demo", password: "demo").isConfigured)
        #expect(!config(host: "").isConfigured)
    }

    @Test("isMockServer identifies the local demo fixture", arguments: [
        ("demo", 9191, true), ("DEMO", 9191, true), ("localhost", 9191, true), ("127.0.0.1", 9191, true),
        ("demo", 9192, false), ("example.com", 9191, false)
    ])
    func isMockServer(host: String, port: Int, expected: Bool) {
        #expect(config(host: host, port: port).isMockServer == expected)
    }

    // MARK: - Decoding

    private func decode(_ json: String) throws -> ServerConfig {
        try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8))
    }

    @Test("Every field survives a round trip")
    func roundTrip() throws {
        let original = ServerConfig(
            host: "example.com", port: 9191, pin: "1234", username: "admin", password: "secret", apiKey: "abc", useHTTPS: true
        )
        #expect(try JSONDecoder().decode(ServerConfig.self, from: JSONEncoder().encode(original)) == original)
    }

    @Test("Missing fields are empty, and port 0 is none")
    func defaults() throws {
        #expect(try decode(#"{"host":"example.com","useHTTPS":true}"#) == config(host: "example.com", useHTTPS: true))
        #expect(try decode(#"{"host":"x","port":0,"username":"u","password":"p","apiKey":"k","useHTTPS":false}"#)
            == config(host: "x", username: "u", password: "p", apiKey: "k"))
    }
}
