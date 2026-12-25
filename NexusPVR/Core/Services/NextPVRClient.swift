//
//  NextPVRClient.swift
//  nextpvr-apple-client
//
//  NextPVR API client with MD5 authentication
//

import Foundation
import Combine

@MainActor
final class NextPVRClient: ObservableObject, ConnectedPVRClient {
    @Published private(set) var isAuthenticated = false
    @Published private(set) var isConnecting = false
    @Published private(set) var lastError: PVRClientError?
    /// Set when a requested transcode couldn't be started and playback fell back
    /// to the original stream, so the player can say so once rather than leaving
    /// the user to wonder why their quality setting did nothing.
    @Published var streamQualityNotice: String?

    let connection: PVRConnection
    private(set) var sid: String?
    let deviceName = Brand.deviceName
    private var authInProgress: Task<Void, Error>?
    /// Channel of the live timeshift stream currently registered with the server,
    /// so it can be released on teardown or channel change.
    var activeLiveChannelId: Int?
    /// Set while `startLiveStream` polls for readiness, before the stream is marked
    /// active — the readiness poll uses the same renewal call.
    var isStartingLiveStream = false
    var lastStreamInfoAt: Date = .distantPast
    /// Base `/live` URL of the active timeshift stream, used to build seek URLs.
    var activeLiveStreamURL: URL?
    /// Channel of the server-side transcode currently running for this session,
    /// so it can be stopped on teardown or channel change. Mutually exclusive
    /// with `activeLiveChannelId`: a stream is either direct or transcoded.
    var activeTranscodeChannelId: Int?
    /// Address the player was given for the open live stream, direct or
    /// transcoded — see `stopLiveStream(openedAt:)`.
    var openLiveStreamURL: URL?
    /// SID the open live stream belongs to. Playing a recording signs in again
    /// (`refreshSessionForStreaming`), and the server doesn't recognise the
    /// stream under the new SID, so it is renewed and stopped under this one.
    var liveStreamSID: String?

    /// Live TV stream quality, read from user preferences when a stream starts.
    /// Overridable so tests can drive the transcode path without writing to the
    /// shared preferences store.
    var streamQualityOverride: StreamQuality?

    init(config: ServerConfig? = nil,
         networkEventLogger: some NetworkEventLogging = Dependencies.networkEventLog,
         networkPath: any NetworkPathReporting = Dependencies.networkPathReporter) {
        connection = PVRConnection(config: config, eventLogger: networkEventLogger, networkPath: networkPath)
    }

    func updateConfig(_ newConfig: ServerConfig) {
        connection.config = newConfig
        disconnect()
    }

    func disconnect() {
        sid = nil
        liveStreamSID = nil
        isAuthenticated = false
    }

    // MARK: - Authentication

    /// Stream URLs use SID directly and bypass API request 401 handling.
    /// Renewing the session at stream start avoids stale-SID playback failures.
    /// Returns the new SID.
    func refreshSessionForStreaming() async throws -> String {
        sid = nil
        isAuthenticated = false
        try await authenticate()
        guard let sid else { throw PVRClientError.sessionExpired }
        return sid
    }

    /// NextPVR signs in again on every return to the foreground: its SID
    /// can expire while the app is in the background.
    func resumeSession() async throws {
        try await authenticate()
    }

    func authenticate() async throws {
        guard !config.isDemoMode else { isAuthenticated = true; return }
        guard config.isConfigured else { throw PVRClientError.notConfigured }

        // Coalesce concurrent auth calls — only one in-flight at a time
        if let existing = authInProgress {
            return try await existing.value
        }

        let task = Task { try await self.signIn() }
        authInProgress = task
        defer { authInProgress = nil }
        try await task.value
    }

    private func signIn() async throws {
        isConnecting = true
        lastError = nil
        defer { isConnecting = false }

        do {
            logAuth("/session", "Starting NextPVR authentication against \(baseURL)")
            connection.log("INFO", "/session", "Using server URL \(baseURL)")

            // Step 1: Initiate session
            logAuth("/session.initiate", "Preparing session initiation")
            let (initiateData, initiated): (Data, SessionInitiateResponse) = try await sessionStep(
                "session.initiate&ver=1.0&device=\(deviceName)"
            )
            guard let tempSid = initiated.sid, let salt = initiated.salt else {
                logAuth("/session.initiate", "Initiate response missing sid or salt", success: false, size: initiateData.count)
                throw PVRClientError.invalidResponse
            }
            logAuth("/session.initiate", "Received sid and salt", size: initiateData.count)

            // Step 2: Login with the hash of the PIN and the salt
            logAuth("/session.login", "Submitting login request")
            let (loginData, login): (Data, SessionLoginResponse) = try await sessionStep(
                "session.login&sid=\(tempSid)&md5=\(MD5Hasher.login(pin: config.pin, salt: salt))"
            )
            guard login.isSuccess else {
                logAuth("/session.login", "Authentication failed: session.login did not return ok",
                        success: false, size: loginData.count)
                throw PVRClientError.authenticationFailed
            }
            sid = tempSid
            isAuthenticated = true
            logAuth("/session.login", "Authentication succeeded", size: loginData.count)
        } catch let error as PVRClientError {
            lastError = error
            logAuth("/session", "Authentication error: \(error.localizedDescription)", success: false)
            throw error
        } catch {
            lastError = .networkError(error)
            logAuth("/session", "Authentication threw unexpected error: \(error.localizedDescription)", success: false)
            throw PVRClientError.networkError(error)
        }
    }

    private func sessionStep<T: Decodable>(_ methodAndParameters: String) async throws -> (Data, T) {
        guard let url = connection.url("/services/service?method=\(methodAndParameters)&format=json") else {
            throw PVRClientError.notConfigured
        }
        let (data, _) = try await connection.data(from: url, connecting: true)
        return (data, try JSONDecoder().decode(T.self, from: data))
    }

    private func logAuth(_ step: String, _ detail: String, success: Bool = true, size: Int = 0) {
        connection.log("AUTH", step, detail, success: success, size: size)
    }

    // MARK: - API Requests

    func request<T: Decodable>(_ method: String, params: [String: String] = [:]) async throws -> T {
        if !isAuthenticated {
            try await authenticate()
        }
        guard let sid else { throw PVRClientError.sessionExpired }

        let query = [("method", method), ("sid", sid), ("format", "json")] + params.map { ($0.key, $0.value) }
        guard let url = connection.url("/services/service", query: query) else {
            throw PVRClientError.invalidResponse
        }

        do {
            let (data, response) = try await connection.data(from: url)
            if response.httpStatus == 401 {
                // Session expired, re-authenticate
                isAuthenticated = false
                return try await request(method, params: params)
            }
            return try JSONDecoder().decode(T.self, from: data)
        } catch let error as PVRClientError {
            throw error
        } catch is DecodingError {
            throw PVRClientError.invalidResponse
        } catch {
            throw PVRClientError.networkError(error)
        }
    }

    /// Sends a request whose only answer is whether it worked, throwing
    /// "Failed to `action`" when it didn't.
    func perform(_ method: String, params: [String: String], action: String) async throws {
        let response: APIResponse = try await request(method, params: params)
        guard response.isSuccess else { throw PVRClientError.apiError("Failed to \(action)") }
    }

    func clearStreamQualityNotice() {
        streamQualityNotice = nil
    }

    func streamAuthHeaders() -> [String: String] {
        [:]  // NextPVR uses SID in URL
    }
}
