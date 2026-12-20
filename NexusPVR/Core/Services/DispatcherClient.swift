//
//  DispatcherClient.swift
//  DispatcherPVR
//
//  Dispatcharr REST API client with JWT authentication
//

import Foundation
import Combine

@MainActor
final class DispatcherClient: ObservableObject, PVRClientProtocol, VODProviding, DispatcharrAppDataTransport {
    @Published private(set) var isAuthenticated = false
    @Published private(set) var isConnecting = false

    private(set) var config: ServerConfig
    private let networkPath: any NetworkPathReporting
    private var accessToken: String? {
        didSet {
            guard accessToken != oldValue else { return }
            // Streams already playing pick up the new token on their next request.
            StreamHeaderOverride.setAuthorization(accessToken.map { "Bearer \($0)" })
            scheduleTokenRenewal()
        }
    }
    private var refreshToken: String?
    private var tokenRenewalTask: Task<Void, Never>?
    /// When true, use `X-API-Key` header instead of `Bearer` JWT
    private var useApiKeyAuth = false
    /// When true, use output/XC endpoints instead of REST API (for Streamer users)
    var useOutputEndpoints = false
    /// Whether the server honours `start`/`end` on `/api/epg/grid/` (#157).
    /// nil until probed: an older server ignores the parameters and answers
    /// its fixed 25h window, so support can't be assumed.
    private var gridWindowSupport: Bool?
    private var gridWindowProbe: Task<Data?, Error>?
    /// Whether the server has native HLS live output that this user can stop
    /// (#193). nil until probed; Settings only offers the format when true.
    @Published private(set) var hlsOutputSupported: Bool?
    /// What Dispatcharr would pick for this user (their Output Format
    /// override, else the server default), for the Server default choice
    /// (#204). nil until read; read once per session and again whenever
    /// Settings opens.
    @Published private(set) var serverOutputFormat: LiveStreamFormat?
    private var hlsProbe: Task<Bool?, Never>?
    /// Token of the HLS session the last live URL opened, stopped when
    /// playback ends or another channel opens.
    private var activeHLSToken: String?
    /// The playlist the player was given for that session — see
    /// `stopLiveStream(openedAt:)`.
    private var activeHLSPlaylist: URL?
    /// Copy of the playback positions in the user's app data on the server
    /// (#199), on servers that have the endpoint.
    private(set) lazy var positionSync: DispatcharrPositionSync = {
        let sync = DispatcharrPositionSync(transport: self)
        sync.onSupportChange = { [weak self, unowned sync] _ in
            self?.syncsPositionsViaServer = sync.syncsWithServer
        }
        return sync
    }()
    /// Mirrors `positionSync.syncsWithServer` for Settings (#199).
    @Published private(set) var syncsPositionsViaServer = false
    private var authInProgress: Task<Void, Error>?
    /// Set when the token endpoint answered 429: no sign-in is attempted
    /// before this time, so retries don't keep the server's limit tripped.
    private var signInNotBefore: Date?
    private let session: URLSession
    /// Session for user-initiated connect attempts. Unlike `session` it never
    /// waits for connectivity, so an unreachable or unresolvable host surfaces a
    /// real error in seconds instead of parking the Save spinner for minutes.
    private let connectSession: URLSession
    private let networkEventLogger: any NetworkEventLogging
    /// Maps tvg_id (e.g. "TSN1.ca") → channel ids for EPG lookups.
    /// Multiple live-event channels can share the same dummy EPG source/tvg_id.
    private var tvgIdToChannelIds: [String: [Int]] = [:]
    /// Maps Dispatcharr epg_data_id → channel ids for dummy-source EPG lookups.
    private var epgDataIdToChannelIds: [Int: [Int]] = [:]
    /// Maps channel id → logo id for icon URLs
    private var channelIdToLogoId: [Int: Int] = [:]
    /// Maps channel id → UUID for stream URLs
    private var channelIdToUUID: [Int: String] = [:]
    /// Maps channel UUID → channel id. The proxy status API reports UUIDs, while the
    /// channel REST endpoints take ids, so stream switching needs the reverse lookup.
    private var uuidToChannelId: [String: Int] = [:]
    /// Direct logo URLs from M3U/XC parsing, keyed by channel ID
    private var channelLogoURLs: [Int: String] = [:]
    /// Channel groups extracted from M3U group-title or XC categories
    private var outputChannelGroups: [ChannelGroup] = []
    /// In-memory map of synthetic recurring IDs -> Dispatcharr series rule, used for cancel.
    private var seriesRuleIndex: [Int: DispatcharrSeriesRuleResponseItem] = [:]
    /// In-memory map of recording id -> playback URL path from Dispatcharr custom_properties.file_url.
    private var recordingIdToPlaybackPath: [Int: String] = [:]
    /// Cache of M3U profile id -> profile name, populated by `getM3UAccounts()`.
    /// Dispatcharr 0.24.0 stopped sending `m3u_profile_name` in /proxy/ts/status,
    /// so we resolve names client-side from the M3U accounts endpoint.
    private var m3uProfileNameCache: [Int: String] = [:]
    /// Active Output Profiles reported by `/api/core/outputprofiles/` (#161).
    /// Nil until a fetch succeeds, so "the endpoint isn't available" can be
    /// told apart from "the server has no profiles". Published so the Settings
    /// picker refreshes when the list arrives.
    @Published private(set) var outputProfiles: [DispatcharrOutputProfile]?
    /// Set when the last `liveStreamURL(channelId:)` could not honour the
    /// user's chosen output profile and fell back to the original stream. The
    /// player shows it once (see `PVRClientProtocol`); nil when nothing to say.
    @Published private(set) var streamQualityNotice: String?

    init(config: ServerConfig? = nil,
         networkEventLogger: some NetworkEventLogging = Dependencies.networkEventLog,
         networkPath: any NetworkPathReporting = Dependencies.networkPathReporter) {
        self.config = config ?? ServerConfig.load()
        self.networkEventLogger = networkEventLogger
        self.networkPath = networkPath
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: configuration)

        let connectConfiguration = URLSessionConfiguration.default
        connectConfiguration.waitsForConnectivity = false
        connectConfiguration.timeoutIntervalForRequest = 15
        connectConfiguration.timeoutIntervalForResource = 30
        self.connectSession = URLSession(configuration: connectConfiguration)
    }

    /// Base URL for every request and playback URL. Resolved per call, so a
    /// network change applies to the next request or stream (#165).
    var baseURL: String {
        config.activeBaseURL(
            onExpensiveNetwork: networkPath.isExpensive,
            currentWiFiSSID: config.customHostMode == .outsideWiFiNetwork ? networkPath.currentWiFiSSID : nil
        )
    }

    var isConfigured: Bool {
        config.isConfigured
    }

    func updateConfig(_ newConfig: ServerConfig) {
        config = newConfig
        accessToken = nil
        refreshToken = nil
        signInNotBefore = nil
        useApiKeyAuth = false
        useOutputEndpoints = false
        gridWindowSupport = nil
        gridWindowProbe?.cancel()
        gridWindowProbe = nil
        hlsOutputSupported = nil
        serverOutputFormat = nil
        hlsProbe?.cancel()
        hlsProbe = nil
        activeHLSToken = nil
        activeHLSPlaylist = nil
        positionSync.reset()
        tvgIdToChannelIds = [:]
        epgDataIdToChannelIds = [:]
        channelIdToUUID = [:]
        uuidToChannelId = [:]
        outputProfiles = nil
        streamQualityNotice = nil
        isAuthenticated = false
    }

    /// Applies a custom host change without dropping the session: both
    /// addresses reach the same server, so the current credentials stay valid.
    func updateCustomHost(_ host: String, mode: CustomHostMode, wiFiSSID: String? = nil) {
        config.customHost = host
        config.customHostMode = mode
        if let wiFiSSID { config.customHostWiFiSSID = wiFiSSID }
    }

    /// Logs `event` tagged with the host it went to: the request URL's when
    /// known, otherwise the active base URL — which differs from the server
    /// address while the custom host is in use (#165).
    private func logNetworkEvent(_ event: NetworkEvent, url: URL? = nil) {
        var event = event
        if event.host == nil {
            event.host = NetworkEvent.hostLabel(for: url)
                ?? NetworkEvent.hostLabel(for: URL(string: baseURL))
        }
        networkEventLogger.log(event)
    }

    // MARK: - Network Logging

    private func sanitizePath(_ url: URL?) -> String {
        guard let url else { return "?" }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let sensitiveKeys: Set<String> = ["username", "password", "api_key", "token"]
        if let items = components?.queryItems {
            components?.queryItems = items.map { item in
                if sensitiveKeys.contains(item.name.lowercased()) {
                    return URLQueryItem(name: item.name, value: "***")
                }
                return item
            }
        }
        let path = components?.path ?? url.path
        if let query = components?.query, !query.isEmpty {
            return "\(path)?\(query)"
        }
        return path
    }

    private static let retryDelays: [Double] = [0.5, 1.0, 2.0, 4.0, 6.0]
    private static let maxAttempts = 5
    private static let retryableHTTPStatusCodes: Set<Int> = [408, 425, 429, 500, 502, 503, 504]
    private static let retryableURLErrorCodes: Set<URLError.Code> = [
        .timedOut,
        .cannotFindHost,
        .cannotConnectToHost,
        .networkConnectionLost,
        .dnsLookupFailed,
        .notConnectedToInternet,
        .internationalRoamingOff,
        .callIsActive,
        .dataNotAllowed,
        .cannotLoadFromNetwork,
        .secureConnectionFailed,
        .badServerResponse,
        .cannotParseResponse
    ]
    private static let retryablePOSIXErrorCodes: Set<POSIXErrorCode> = [
        .ECONNABORTED,
        .ECONNREFUSED,
        .ECONNRESET,
        .EPIPE,
        .ETIMEDOUT
    ]

    private func isRetryableNetworkError(_ error: Error) -> Bool {
        if let urlError = error as? URLError {
            return Self.retryableURLErrorCodes.contains(urlError.code)
        }
        return isRetryableNSError(error as NSError)
    }

    private func isRetryableNSError(_ error: NSError) -> Bool {
        logNetworkEvent(NetworkEvent(
            timestamp: Date(),
            method: "RETRY",
            path: "/retryability/ns-error",
            statusCode: nil,
            isSuccess: false,
            durationMs: 0,
            responseSize: 0,
            errorDetail: "Inspecting NSError domain=\(error.domain) code=\(error.code) desc=\(error.localizedDescription)"
        ))

        if error.domain == NSURLErrorDomain {
            let code = URLError.Code(rawValue: error.code)
            if Self.retryableURLErrorCodes.contains(code) {
                return true
            }
        }

        if error.domain == NSPOSIXErrorDomain,
           let code = POSIXErrorCode(rawValue: Int32(error.code)),
           Self.retryablePOSIXErrorCodes.contains(code) {
            return true
        }

        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isRetryableNSError(underlying)
        }

        logNetworkEvent(NetworkEvent(
            timestamp: Date(),
            method: "RETRY",
            path: "/retryability/ns-error",
            statusCode: nil,
            isSuccess: false,
            durationMs: 0,
            responseSize: 0,
            errorDetail: "NSError is not retryable; returning false for domain=\(error.domain) code=\(error.code)"
        ))
        return false
    }

    private func retryDelay(for attempt: Int) -> Double {
        let base = Self.retryDelays[min(attempt - 1, Self.retryDelays.count - 1)]
        return base + Double(attempt) * 0.15
    }

    private func networkErrorDetail(_ error: Error, attempt: Int, willRetry: Bool) -> String {
        let nsError = error as NSError
        var parts: [String] = []

        if let urlError = error as? URLError {
            parts.append("URLError(\(urlError.code.rawValue): \(urlError.code))")
        } else if nsError.domain == NSURLErrorDomain {
            let code = URLError.Code(rawValue: nsError.code)
            parts.append("URLError(\(nsError.code): \(code))")
        } else {
            parts.append("\(nsError.domain)(\(nsError.code))")
        }

        if let nwPath = nsError.userInfo["NSURLErrorNWPathKey"] {
            parts.append("nwPath=\(nwPath)")
        } else if let legacyPath = nsError.userInfo["_NSURLErrorNWPathKey"] {
            parts.append("nwPath=\(legacyPath)")
        }

        if let failingURL = nsError.userInfo[NSURLErrorFailingURLErrorKey] {
            parts.append("url=\(failingURL)")
        } else if let failingURLString = nsError.userInfo["NSErrorFailingURLStringKey"] {
            parts.append("url=\(failingURLString)")
        }

        parts.append(error.localizedDescription)
        if willRetry {
            parts.append("(retrying \(attempt)/\(Self.maxAttempts))")
        }
        return parts.joined(separator: " ")
    }

    /// - Parameter retriesRateLimit: false for sign-in requests: retrying a
    ///   429 there only extends the server's sign-in limit.
    private func loggedData(
        for request: URLRequest,
        connecting: Bool = false,
        retriesRateLimit: Bool = true,
        expectedStatusCodes: Set<Int> = []
    ) async throws -> (Data, URLResponse) {
        let method = request.httpMethod ?? "GET"
        let path = sanitizePath(request.url)
        let session = connecting ? self.connectSession : self.session
        var lastError: Error?

        for attempt in 1...Self.maxAttempts {
            let start = CFAbsoluteTimeGetCurrent()
            logNetworkEvent(NetworkEvent(
                timestamp: Date(), method: method, path: path,
                statusCode: nil, isSuccess: true,
                durationMs: 0, responseSize: 0,
                errorDetail: "Request started (attempt \(attempt)/\(Self.maxAttempts))"
            ), url: request.url)
            do {
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode
                let ok = status.map { (200...399).contains($0) || expectedStatusCodes.contains($0) } ?? false
                let ms = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
                let shouldRetryHTTP = status.map {
                    Self.retryableHTTPStatusCodes.contains($0) && (retriesRateLimit || $0 != 429)
                } ?? false

                if shouldRetryHTTP && attempt < Self.maxAttempts {
                    logNetworkEvent(NetworkEvent(
                        timestamp: Date(), method: method, path: path,
                        statusCode: status, isSuccess: false,
                        durationMs: ms, responseSize: data.count,
                        errorDetail: "Transient HTTP \(status ?? -1), retrying \(attempt)/\(Self.maxAttempts)"
                    ), url: request.url)
                    let retryDelayNs = UInt64(retryDelay(for: attempt) * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: retryDelayNs)
                    continue
                }

                logNetworkEvent(NetworkEvent(
                    timestamp: Date(), method: method, path: path,
                    statusCode: status, isSuccess: ok,
                    durationMs: ms, responseSize: data.count,
                    errorDetail: ok ? nil : String(data: Data(data.prefix(1024)), encoding: .utf8)
                ), url: request.url)
                return (data, response)
            } catch {
                let ms = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
                lastError = error

                let isTransient = isRetryableNetworkError(error)
                let willRetry = isTransient && attempt < Self.maxAttempts
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(), method: method, path: path,
                    statusCode: nil, isSuccess: false,
                    durationMs: ms, responseSize: 0,
                    errorDetail: networkErrorDetail(error, attempt: attempt, willRetry: willRetry)
                ), url: request.url)

                if willRetry {
                    let retryDelayNs = UInt64(retryDelay(for: attempt) * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: retryDelayNs)
                    continue
                }

                throw error
            }
        }

        throw lastError!
    }

    private func loggedData(from url: URL, connecting: Bool = false) async throws -> (Data, URLResponse) {
        try await loggedData(for: URLRequest(url: url), connecting: connecting)
    }

    // MARK: - Authentication

    func authenticate() async throws {
        guard !config.isDemoMode else { isAuthenticated = true; return }

        guard config.isConfigured else {
            throw PVRClientError.notConfigured
        }

        // Coalesce concurrent auth calls — only one in-flight at a time
        if let existing = authInProgress {
            return try await existing.value
        }

        if let notBefore = signInNotBefore {
            let remaining = notBefore.timeIntervalSinceNow
            if remaining > 0 {
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/jwt",
                    statusCode: nil,
                    isSuccess: false,
                    durationMs: 0,
                    responseSize: 0,
                    errorDetail: "Sign-in skipped: server rate limit, retry in \(Int(remaining.rounded(.up)))s"
                ))
                throw PVRClientError.rateLimited(retryAfter: remaining)
            }
            signInNotBefore = nil
        }

        let task = Task {
            try await self.authenticateImpl()
        }
        authInProgress = task
        defer { authInProgress = nil }
        try await task.value
    }

    private func authenticateImpl() async throws {
        // API key auth: use X-API-Key header, no JWT flow needed
        if !config.apiKey.isEmpty {
            isConnecting = true
            defer { isConnecting = false }

            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: "AUTH",
                path: "/dispatcharr/api-key",
                statusCode: nil,
                isSuccess: true,
                durationMs: 0,
                responseSize: 0,
                errorDetail: "Starting Dispatcharr API key authentication against \(baseURL)"
            ))

            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: "INFO",
                path: "/dispatcharr/api-key",
                statusCode: nil,
                isSuccess: true,
                durationMs: 0,
                responseSize: 0,
                errorDetail: "Using server URL \(baseURL)"
            ))

            // Probe /api/accounts/users/me/ — accessible to all authenticated users regardless of role
            guard let url = URL(string: "\(baseURL)/api/accounts/users/me/") else {
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/api-key",
                    statusCode: nil,
                    isSuccess: false,
                    durationMs: 0,
                    responseSize: 0,
                    errorDetail: "Invalid URL for API key probe"
                ))
                throw PVRClientError.invalidResponse
            }

            var request = URLRequest(url: url)
            request.setValue(config.apiKey, forHTTPHeaderField: "X-API-Key")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            do {
                let (_, response) = try await loggedData(for: request, connecting: true)
                guard let httpResponse = response as? HTTPURLResponse else {
                    logNetworkEvent(NetworkEvent(
                        timestamp: Date(),
                        method: "AUTH",
                        path: "/dispatcharr/api-key",
                        statusCode: nil,
                        isSuccess: false,
                        durationMs: 0,
                        responseSize: 0,
                        errorDetail: "API key probe returned a non-HTTP response"
                    ))
                    throw PVRClientError.invalidResponse
                }
                if httpResponse.statusCode == 401 || httpResponse.statusCode == 403 {
                    logNetworkEvent(NetworkEvent(
                        timestamp: Date(),
                        method: "AUTH",
                        path: "/dispatcharr/api-key",
                        statusCode: httpResponse.statusCode,
                        isSuccess: false,
                        durationMs: 0,
                        responseSize: 0,
                        errorDetail: "API key rejected"
                    ))
                    throw PVRClientError.authenticationFailed
                }
                guard (200...299).contains(httpResponse.statusCode) else {
                    logNetworkEvent(NetworkEvent(
                        timestamp: Date(),
                        method: "AUTH",
                        path: "/dispatcharr/api-key",
                        statusCode: httpResponse.statusCode,
                        isSuccess: false,
                        durationMs: 0,
                        responseSize: 0,
                        errorDetail: "Unexpected API key auth status"
                    ))
                    throw PVRClientError.invalidResponse
                }
                accessToken = config.apiKey
                refreshToken = nil
                useApiKeyAuth = true
                isAuthenticated = true
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/api-key",
                    statusCode: httpResponse.statusCode,
                    isSuccess: true,
                    durationMs: 0,
                    responseSize: 0,
                    errorDetail: "API key authentication succeeded"
                ))
            } catch let error as PVRClientError {
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/api-key",
                    statusCode: nil,
                    isSuccess: false,
                    durationMs: 0,
                    responseSize: 0,
                    errorDetail: "API key authentication error: \(error.localizedDescription)"
                ))
                throw error
            } catch {
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/api-key",
                    statusCode: nil,
                    isSuccess: false,
                    durationMs: 0,
                    responseSize: 0,
                    errorDetail: "API key authentication threw unexpected error: \(error.localizedDescription)"
                ))
                throw PVRClientError.networkError(error)
            }
            return
        }

        isConnecting = true
        defer { isConnecting = false }

        logNetworkEvent(NetworkEvent(
            timestamp: Date(),
            method: "AUTH",
            path: "/dispatcharr/jwt",
            statusCode: nil,
            isSuccess: true,
            durationMs: 0,
            responseSize: 0,
            errorDetail: "Starting Dispatcharr JWT authentication against \(baseURL)"
        ))

        logNetworkEvent(NetworkEvent(
            timestamp: Date(),
            method: "INFO",
            path: "/dispatcharr/jwt",
            statusCode: nil,
            isSuccess: true,
            durationMs: 0,
            responseSize: 0,
            errorDetail: "Using server URL \(baseURL)"
        ))

        if await resumeSavedSession() { return }

        guard let url = URL(string: "\(baseURL)/api/accounts/token/") else {
            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: "AUTH",
                path: "/dispatcharr/jwt",
                statusCode: nil,
                isSuccess: false,
                durationMs: 0,
                responseSize: 0,
                errorDetail: "Invalid URL for token endpoint"
            ))
            throw PVRClientError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: String] = [
            "username": config.username,
            "password": config.password
        ]
        request.httpBody = try JSONEncoder().encode(body)

        do {
            let (data, response) = try await loggedData(for: request, connecting: true, retriesRateLimit: false)

            guard let httpResponse = response as? HTTPURLResponse else {
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/jwt",
                    statusCode: nil,
                    isSuccess: false,
                    durationMs: 0,
                    responseSize: data.count,
                    errorDetail: "Token endpoint returned a non-HTTP response"
                ))
                throw PVRClientError.invalidResponse
            }

            if httpResponse.statusCode == 401 || httpResponse.statusCode == 400 {
                // JWT failed — try XC API as fallback (password may be XC, not Django)
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/jwt",
                    statusCode: httpResponse.statusCode,
                    isSuccess: false,
                    durationMs: 0,
                    responseSize: data.count,
                    errorDetail: "JWT auth rejected, trying XC fallback"
                ))
                if try await authenticateViaXC() { return }
                throw PVRClientError.authenticationFailed
            }

            if httpResponse.statusCode == 429 {
                let delay = RetryAfter.delay(from: httpResponse.value(forHTTPHeaderField: "Retry-After"))
                signInNotBefore = Date().addingTimeInterval(delay)
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/jwt",
                    statusCode: 429,
                    isSuccess: false,
                    durationMs: 0,
                    responseSize: data.count,
                    errorDetail: "Server is limiting sign-ins; next attempt in \(Int(delay))s"
                ))
                throw PVRClientError.rateLimited(retryAfter: delay)
            }

            guard httpResponse.statusCode == 200 else {
                logNetworkEvent(NetworkEvent(
                    timestamp: Date(),
                    method: "AUTH",
                    path: "/dispatcharr/jwt",
                    statusCode: httpResponse.statusCode,
                    isSuccess: false,
                    durationMs: 0,
                    responseSize: data.count,
                    errorDetail: "Unexpected token endpoint status"
                ))
                throw PVRClientError.invalidResponse
            }

            let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
            accessToken = tokenResponse.access
            refreshToken = tokenResponse.refresh
            DispatcharrSessionStore.save(access: tokenResponse.access, refresh: tokenResponse.refresh, for: config)
            useApiKeyAuth = false
            isAuthenticated = true
            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: "AUTH",
                path: "/dispatcharr/jwt",
                statusCode: httpResponse.statusCode,
                isSuccess: true,
                durationMs: 0,
                responseSize: data.count,
                errorDetail: "JWT authentication succeeded"
            ))
        } catch let error as PVRClientError {
            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: "AUTH",
                path: "/dispatcharr/jwt",
                statusCode: nil,
                isSuccess: false,
                durationMs: 0,
                responseSize: 0,
                errorDetail: "JWT authentication error: \(error.localizedDescription)"
            ))
            throw error
        } catch {
            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: "AUTH",
                path: "/dispatcharr/jwt",
                statusCode: nil,
                isSuccess: false,
                durationMs: 0,
                responseSize: 0,
                errorDetail: "JWT authentication threw unexpected error: \(error.localizedDescription)"
            ))
            throw PVRClientError.networkError(error)
        }
    }

    /// Try authenticating via XC API (for streamer users with XC credentials)
    private func authenticateViaXC() async throws -> Bool {
        guard !config.username.isEmpty, !config.password.isEmpty else { return false }
        let encodedUser = config.username.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? config.username
        let encodedPass = config.password.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? config.password
        guard let xcURL = URL(string: "\(baseURL)/player_api.php?username=\(encodedUser)&password=\(encodedPass)") else { return false }

        logNetworkEvent(NetworkEvent(
            timestamp: Date(),
            method: "AUTH",
            path: "/dispatcharr/xc",
            statusCode: nil,
            isSuccess: true,
            durationMs: 0,
            responseSize: 0,
            errorDetail: "Attempting XC fallback authentication"
        ))

        let (_, xcResponse) = try await loggedData(from: xcURL, connecting: true)
        guard let httpResponse = xcResponse as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: "AUTH",
                path: "/dispatcharr/xc",
                statusCode: (xcResponse as? HTTPURLResponse)?.statusCode,
                isSuccess: false,
                durationMs: 0,
                responseSize: 0,
                errorDetail: "XC fallback authentication failed"
            ))
            return false
        }

        // XC auth succeeded — mark as authenticated without JWT tokens
        useApiKeyAuth = false
        useOutputEndpoints = true
        isAuthenticated = true
        logNetworkEvent(NetworkEvent(
            timestamp: Date(),
            method: "AUTH",
            path: "/dispatcharr/xc",
            statusCode: httpResponse.statusCode,
            isSuccess: true,
            durationMs: 0,
            responseSize: 0,
            errorDetail: "XC fallback authentication succeeded"
        ))
        return true
    }

    func disconnect() {
        accessToken = nil
        refreshToken = nil
        DispatcharrSessionStore.clear()
        useApiKeyAuth = false
        isAuthenticated = false
    }

    /// Uses the session saved by an earlier launch (or by the Top Shelf
    /// extension) instead of signing in: the access token while it is valid,
    /// else a renewal with the refresh token. False when a sign-in is needed.
    private func resumeSavedSession() async -> Bool {
        guard let saved = DispatcharrSessionStore.load(for: config) else { return false }
        if JWTExpiry.isValid(saved.access) {
            accessToken = saved.access
            refreshToken = saved.refresh
        } else if let refresh = saved.refresh {
            refreshToken = refresh
            guard (try? await refreshAccessToken()) != nil else {
                refreshToken = nil
                return false
            }
        } else {
            return false
        }
        useApiKeyAuth = false
        isAuthenticated = true
        logNetworkEvent(NetworkEvent(
            timestamp: Date(),
            method: "AUTH",
            path: "/dispatcharr/jwt",
            statusCode: nil,
            isSuccess: true,
            durationMs: 0,
            responseSize: 0,
            errorDetail: "Resumed the saved session; no sign-in needed"
        ))
        return true
    }

    /// Back in the foreground: keep the session when it is still good
    /// instead of signing in again. A valid access token is kept as is; an
    /// expired one is refreshed; only when that fails does it sign in.
    /// Each sign-in counts against Dispatcharr's limit, and the app comes
    /// to the foreground often (Apple TV wake, app switching).
    func resumeSession() async throws {
        guard !config.isDemoMode else { isAuthenticated = true; return }
        // API keys and the XC fallback don't expire like a JWT.
        if isAuthenticated && (useApiKeyAuth || useOutputEndpoints) { return }
        guard isAuthenticated, let accessToken else {
            try await authenticate()
            return
        }
        if JWTExpiry.isValid(accessToken) { return }
        do {
            try await refreshAccessToken()
        } catch {
            isAuthenticated = false
            try await authenticate()
        }
    }

    // MARK: - User Info

    private struct UserMeResponse: Decodable {
        let user_level: Int
    }

    func fetchUserLevel() async throws -> Int {
        guard !config.isDemoMode else { return 10 }
        // XC-only users have no JWT/API key — they are always streamers (level 0)
        if useOutputEndpoints && accessToken == nil {
            return 0
        }
        guard let url = URL(string: "\(baseURL)/api/accounts/users/me/") else {
            throw PVRClientError.invalidResponse
        }
        let response: UserMeResponse = try await authenticatedRequest(url)
        return response.user_level
    }

    // MARK: - Token Refresh

    /// Renews a JWT access token 5 minutes before it expires. During a long
    /// recording mpv fetches every chunk with the token while the app may
    /// send no request of its own, so waiting for a 401 to renew would let
    /// the stream fail first. API keys don't expire and have no `exp`.
    private func scheduleTokenRenewal() {
        tokenRenewalTask?.cancel()
        tokenRenewalTask = nil
        guard let accessToken, let expiry = JWTExpiry.expirationDate(of: accessToken) else { return }
        let delay = max(expiry.timeIntervalSinceNow - 300, 30)
        tokenRenewalTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            await self.renewTokenBeforeExpiry()
        }
    }

    private func renewTokenBeforeExpiry() async {
        guard isAuthenticated, !useApiKeyAuth else { return }
        do {
            try await refreshAccessToken()
        } catch {
            isAuthenticated = false
            try? await authenticate()
        }
    }

    private func refreshAccessToken() async throws {
        guard let refreshToken else {
            DispatcharrSessionStore.clear()
            throw PVRClientError.sessionExpired
        }

        guard let url = URL(string: "\(baseURL)/api/accounts/token/refresh/") else {
            throw PVRClientError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = ["refresh": refreshToken]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await loggedData(for: request, retriesRateLimit: false)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            // Refresh failed, need full re-auth
            self.refreshToken = nil
            DispatcharrSessionStore.clear()
            throw PVRClientError.sessionExpired
        }

        let tokenResponse = try JSONDecoder().decode(TokenRefreshResponse.self, from: data)
        accessToken = tokenResponse.access
        // Servers that rotate refresh tokens send a new one.
        if let rotated = tokenResponse.refresh {
            self.refreshToken = rotated
        }
        DispatcharrSessionStore.save(access: tokenResponse.access, refresh: self.refreshToken, for: config)
    }

    // MARK: - Authenticated Requests

    private func authenticatedRequest<T: Decodable>(_ url: URL, method: String = "GET", body: Data? = nil) async throws -> T {
        let data = try await authenticatedRequestData(url, method: method, body: body)
        do {
            return try await Self.decodeOffMainActor(data)
        } catch is DecodingError {
            throw PVRClientError.invalidResponse
        }
    }

    private func authenticatedRequestData(_ url: URL, method: String = "GET", body: Data? = nil) async throws -> Data {
        let (data, httpResponse) = try await authenticatedResponse(url, method: method, body: body)

        guard (200...299).contains(httpResponse.statusCode) else {
            let detail = dispatcharrAPIErrorMessage(from: data)
            let fallbackBody = String(data: Data(data.prefix(512)), encoding: .utf8) ?? ""
            let message = detail ?? (fallbackBody.isEmpty ? "Request failed with status \(httpResponse.statusCode)" : fallbackBody)
            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: method,
                path: sanitizePath(url),
                statusCode: httpResponse.statusCode,
                isSuccess: false,
                durationMs: 0,
                responseSize: data.count,
                errorDetail: message
            ), url: url)
            throw PVRClientError.apiError("HTTP \(httpResponse.statusCode): \(message)")
        }

        return data
    }

    /// Sends an authenticated request and returns the response whatever its
    /// status, after the 401 refresh/re-auth dance. `expectedStatusCodes` are
    /// non-2xx answers the caller asked for, so they aren't logged as failures.
    private func authenticatedResponse(
        _ url: URL,
        method: String = "GET",
        body: Data? = nil,
        expectedStatusCodes: Set<Int> = []
    ) async throws -> (Data, HTTPURLResponse) {
        if !isAuthenticated {
            try await authenticate()
        }

        guard let accessToken else {
            throw PVRClientError.sessionExpired
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        if useApiKeyAuth {
            request.setValue(accessToken, forHTTPHeaderField: "X-API-Key")
        } else {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }

        do {
            let (data, response) = try await loggedData(for: request, expectedStatusCodes: expectedStatusCodes)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw PVRClientError.invalidResponse
            }

            if httpResponse.statusCode == 401 {
                if useApiKeyAuth {
                    // API key auth doesn't support refresh — re-authenticate
                    isAuthenticated = false
                    try await authenticate()
                    return try await authenticatedResponse(url, method: method, body: body, expectedStatusCodes: expectedStatusCodes)
                }
                // Try refreshing the token
                do {
                    try await refreshAccessToken()
                    return try await authenticatedResponse(url, method: method, body: body, expectedStatusCodes: expectedStatusCodes)
                } catch {
                    // Refresh failed, full re-auth. Drop the saved session
                    // first, or sign-in would resume the rejected token.
                    DispatcharrSessionStore.clear()
                    isAuthenticated = false
                    try await authenticate()
                    return try await authenticatedResponse(url, method: method, body: body, expectedStatusCodes: expectedStatusCodes)
                }
            }

            return (data, httpResponse)
        } catch let error as PVRClientError {
            throw error
        } catch {
            throw PVRClientError.networkError(error)
        }
    }

    private func dispatcharrAPIErrorMessage(from data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        guard let payload = try? JSONDecoder().decode(DispatcharrAPIErrorResponse.self, from: data) else { return nil }
        return payload.bestMessage
    }

    /// Decode JSON off the main actor to avoid blocking the UI
    private nonisolated static func decodeOffMainActor<T: Decodable>(_ data: Data) async throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }

    private func authenticatedRequestNoContent(_ url: URL, method: String = "DELETE") async throws {
        if !isAuthenticated {
            try await authenticate()
        }

        guard let accessToken else {
            throw PVRClientError.sessionExpired
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        if useApiKeyAuth {
            request.setValue(accessToken, forHTTPHeaderField: "X-API-Key")
        } else {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }

        let (_, response) = try await loggedData(for: request)

        if let httpResponse = response as? HTTPURLResponse {
            if httpResponse.statusCode == 401 {
                if useApiKeyAuth {
                    isAuthenticated = false
                    try await authenticate()
                    try await authenticatedRequestNoContent(url, method: method)
                    return
                }
                do {
                    try await refreshAccessToken()
                    try await authenticatedRequestNoContent(url, method: method)
                    return
                } catch {
                    DispatcharrSessionStore.clear()
                    isAuthenticated = false
                    try await authenticate()
                    try await authenticatedRequestNoContent(url, method: method)
                    return
                }
            }

            guard (200...299).contains(httpResponse.statusCode) else {
                throw PVRClientError.apiError("Request failed with status \(httpResponse.statusCode)")
            }
        }
    }

    /// Fetch all items from a paginated Dispatcharr endpoint
    /// - Parameter maxPages: Maximum number of pages to fetch (0 = unlimited). Prevents unbounded memory usage for large datasets.
    private func fetchAllPages<T: Decodable & Sendable>(_ url: URL, maxPages: Int = 0) async throws -> [T] {
        // Fetch page 1 to get total count and page size
        let firstResponse: DispatcharrListResponse<T> = try await authenticatedRequest(url)
        var allItems = firstResponse.allItems

        guard let totalCount = firstResponse.count, totalCount > allItems.count else {
            return allItems
        }

        // Determine page size from the URL or from what we received
        let pageSize = allItems.count
        guard pageSize > 0 else { return allItems }
        let totalPages = (totalCount + pageSize - 1) / pageSize
        let pagesToFetch = maxPages > 0 ? min(totalPages, maxPages) : totalPages

        if pagesToFetch <= 1 { return allItems }

        // Fetch remaining pages concurrently
        let results = try await withThrowingTaskGroup(of: (Int, [T]).self) { group in
            for page in 2...pagesToFetch {
                var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
                var queryItems = components.queryItems ?? []
                queryItems.removeAll { $0.name == "page" }
                queryItems.append(URLQueryItem(name: "page", value: String(page)))
                components.queryItems = queryItems

                group.addTask {
                    let response: DispatcharrListResponse<T> = try await self.authenticatedRequest(components.url!)
                    return (page, response.allItems)
                }
            }

            var pageResults = [(Int, [T])]()
            for try await result in group {
                pageResults.append(result)
            }
            return pageResults.sorted { $0.0 < $1.0 }
        }

        for (_, items) in results {
            allItems.append(contentsOf: items)
        }

        return allItems
    }

    // MARK: - Channels

    func getChannels() async throws -> [Channel] {
        guard !config.isDemoMode else { return DemoDataProvider.channels }
        if useOutputEndpoints {
            if !config.password.isEmpty && !config.username.isEmpty && config.apiKey.isEmpty {
                return try await getChannelsFromXC()
            }
            return try await getChannelsFromM3U()
        }
        // Request large page to minimize pagination round-trips
        guard let url = URL(string: "\(baseURL)/api/channels/channels/?page_size=10000") else {
            throw PVRClientError.invalidResponse
        }

        let channelsStart = CFAbsoluteTimeGetCurrent()
        let items: [DispatcharrChannel] = try await fetchAllPages(url)
        print("[Dispatcharr] Fetched \(items.count) channels in \(String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - channelsStart) * 1000))ms")

        // Build lookup maps for EPG, logo, and stream URL resolution
        tvgIdToChannelIds = [:]
        epgDataIdToChannelIds = [:]
        channelIdToLogoId = [:]
        channelIdToUUID = [:]
        uuidToChannelId = [:]
        for ch in items {
            if let tvgId = ch.tvgId, !tvgId.isEmpty {
                tvgIdToChannelIds[tvgId, default: []].appendIfMissing(ch.id)
            }
            if let epgDataId = ch.epgDataId {
                epgDataIdToChannelIds[epgDataId, default: []].appendIfMissing(ch.id)
            }
            if let logoId = ch.logoId {
                channelIdToLogoId[ch.id] = logoId
            }
            if let uuid = ch.uuid, !uuid.isEmpty {
                channelIdToUUID[ch.id] = uuid
                uuidToChannelId[uuid] = ch.id
                tvgIdToChannelIds[uuid, default: []].appendIfMissing(ch.id)
            }
        }

        // Resolve EPG data tvg_ids concurrently for channels where the channel's tvg_id
        // differs from the EPG source's tvg_id (e.g. "CBCNews.ca" vs "CBCNewsNetwork.ca")
        let epgResolveStart = CFAbsoluteTimeGetCurrent()
        let channelsNeedingResolve = items.filter { $0.epgDataId != nil }
        let concurrencyLimit = 20
        let resolvedMappings = await withTaskGroup(of: (Int, String?).self) { group in
            var results = [(Int, String?)]()
            var index = 0

            for ch in channelsNeedingResolve {
                guard let epgDataId = ch.epgDataId else { continue }
                guard let epgURL = URL(string: "\(baseURL)/api/epg/epgdata/\(epgDataId)/") else { continue }

                if index >= concurrencyLimit {
                    if let result = await group.next() {
                        results.append(result)
                    }
                }

                let channelId = ch.id
                group.addTask { [weak self] in
                    guard let self else { return (channelId, nil) }
                    do {
                        let epgData: DispatcharrEPGData = try await self.authenticatedRequest(epgURL)
                        return (channelId, epgData.tvgId)
                    } catch {
                        return (channelId, nil)
                    }
                }
                index += 1
            }

            for await result in group {
                results.append(result)
            }
            return results
        }
        for (channelId, epgTvgId) in resolvedMappings {
            if let epgTvgId, !epgTvgId.isEmpty {
                tvgIdToChannelIds[epgTvgId, default: []].appendIfMissing(channelId)
            }
        }
        print("[Dispatcharr] Resolved \(channelsNeedingResolve.count) EPG data mappings in \(String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - epgResolveStart) * 1000))ms")

        return items.map { $0.toChannel() }
    }

    /// Lightweight fetch of just the catch-up capability per channel (#119),
    /// for enriching a channel list already loaded via
    /// `getChannelSummary(profileId:)` — confirmed against a live server
    /// that its `summary/` serializer omits `is_catchup`/`catchup_days`
    /// entirely (unlike the full `ChannelSerializer`). Skips the tvg_id/EPG
    /// resolution `getChannels()` does, since callers only need these two
    /// fields. Keyed by channel id.
    func getChannelCatchupInfo() async throws -> [Int: (isCatchup: Bool, catchupDays: Int)] {
        guard !config.isDemoMode, !useOutputEndpoints else { return [:] }
        guard let url = URL(string: "\(baseURL)/api/channels/channels/?page_size=10000") else {
            throw PVRClientError.invalidResponse
        }
        let items: [DispatcharrChannel] = try await fetchAllPages(url)
        var result: [Int: (isCatchup: Bool, catchupDays: Int)] = [:]
        for item in items {
            result[item.id] = (isCatchup: item.isCatchup, catchupDays: item.catchupDays)
        }
        return result
    }

    func getChannelSummary(profileId: Int? = nil) async throws -> [Channel] {
        guard !config.isDemoMode else { return DemoDataProvider.channels }
        if useOutputEndpoints {
            return try await getChannels()
        }

        var components = URLComponents(string: "\(baseURL)/api/channels/channels/summary/")!
        var queryItems = [URLQueryItem(name: "page_size", value: "10000")]
        if let profileId {
            queryItems.append(URLQueryItem(name: "channel_profile_id", value: String(profileId)))
        }
        components.queryItems = queryItems
        guard let url = components.url else {
            throw PVRClientError.invalidResponse
        }

        let channelsStart = CFAbsoluteTimeGetCurrent()
        let items: [DispatcharrChannel] = try await fetchAllPages(url)
        print("[Dispatcharr] Fetched \(items.count) channel summaries in \(String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - channelsStart) * 1000))ms")

        tvgIdToChannelIds = [:]
        epgDataIdToChannelIds = [:]
        channelIdToLogoId = [:]
        channelIdToUUID = [:]
        uuidToChannelId = [:]
        for ch in items {
            if let tvgId = ch.tvgId, !tvgId.isEmpty {
                tvgIdToChannelIds[tvgId, default: []].appendIfMissing(ch.id)
            }
            if let epgDataId = ch.epgDataId {
                epgDataIdToChannelIds[epgDataId, default: []].appendIfMissing(ch.id)
            }
            if let logoId = ch.logoId {
                channelIdToLogoId[ch.id] = logoId
            }
            if let uuid = ch.uuid, !uuid.isEmpty {
                channelIdToUUID[ch.id] = uuid
                uuidToChannelId[uuid] = ch.id
                tvgIdToChannelIds[uuid, default: []].appendIfMissing(ch.id)
            }
        }

        let epgResolveStart = CFAbsoluteTimeGetCurrent()
        let channelsNeedingResolve = items.filter { $0.epgDataId != nil }
        let concurrencyLimit = 20
        let resolvedMappings = await withTaskGroup(of: (Int, String?).self) { group in
            var results = [(Int, String?)]()
            var index = 0

            for ch in channelsNeedingResolve {
                guard let epgDataId = ch.epgDataId else { continue }
                guard let epgURL = URL(string: "\(baseURL)/api/epg/epgdata/\(epgDataId)/") else { continue }

                if index >= concurrencyLimit {
                    if let result = await group.next() {
                        results.append(result)
                    }
                }

                let channelId = ch.id
                group.addTask { [weak self] in
                    guard let self else { return (channelId, nil) }
                    do {
                        let epgData: DispatcharrEPGData = try await self.authenticatedRequest(epgURL)
                        return (channelId, epgData.tvgId)
                    } catch {
                        return (channelId, nil)
                    }
                }
                index += 1
            }

            for await result in group {
                results.append(result)
            }
            return results
        }
        for (channelId, epgTvgId) in resolvedMappings {
            if let epgTvgId, !epgTvgId.isEmpty {
                tvgIdToChannelIds[epgTvgId, default: []].appendIfMissing(channelId)
            }
        }
        print("[Dispatcharr] Resolved \(channelsNeedingResolve.count) summary EPG data mappings in \(String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - epgResolveStart) * 1000))ms")

        return items.map { $0.toChannel() }
    }

    func getChannelProfiles() async throws -> [ChannelProfile] {
        guard !config.isDemoMode else { return DemoDataProvider.channelProfiles }
        if useOutputEndpoints { return [] }
        guard let url = URL(string: "\(baseURL)/api/channels/profiles/") else {
            throw PVRClientError.invalidResponse
        }
        let profiles: [ChannelProfile] = try await fetchAllPages(url)
        return profiles
    }

    func getChannelGroups() async throws -> [ChannelGroup] {
        guard !config.isDemoMode else { return DemoDataProvider.channelGroups }
        if useOutputEndpoints { return outputChannelGroups }
        guard let url = URL(string: "\(baseURL)/api/channels/groups/") else {
            throw PVRClientError.invalidResponse
        }
        return try await fetchAllPages(url)
    }

    // MARK: - EPG / Listings

    /// Listings for one channel, from the grid's default window (now-1h to
    /// now+24h) — callers only need what is on now and next.
    func getListings(channelId: Int) async throws -> [Program] {
        guard !config.isDemoMode else { return DemoDataProvider.listings(for: channelId) }
        guard let url = DispatcharrGridWindow.url(baseURL: baseURL, window: nil, profileId: nil) else {
            throw PVRClientError.invalidResponse
        }
        let data = try await authenticatedRequestData(url)
        return try await mapGrid(data).listings[channelId] ?? []
    }

    /// Fast first-paint EPG fetch via /api/epg/grid/ — returns programs in the
    /// real Dispatcharr grid window (now-1h to now+24h). Falls back to the full
    /// listings on the XMLTV path since /output/epg has no time filter.
    func getFastListings(for channels: [Channel], profileId: Int? = nil) async throws -> [Int: [Program]] {
        guard !config.isDemoMode else { return DemoDataProvider.allListings(for: channels) }
        if useOutputEndpoints {
            return try await getAllListingsFromEPG(channels: channels)
        }
        if !isAuthenticated {
            try await authenticate()
        }
        let start = CFAbsoluteTimeGetCurrent()
        let data = try await fastGridData(profileId: profileId)
        let result = try await mapGrid(data).listings
        let count = result.values.reduce(0) { $0 + $1.count }
        print("[Dispatcharr] Grid: \(count) programs across \(result.count) channels in \(String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - start) * 1000))ms")
        return result
    }

    /// Listings overlapping `window`, from the windowed grid (#157). Unlike
    /// `/api/epg/programs/`, the grid includes the programmes Dispatcharr
    /// generates for channels without real EPG, honours EPG overrides and only
    /// covers channels this user can see.
    ///
    /// Returns nil when windows aren't available — the XMLTV fallback, demo
    /// mode, or a server that predates them — so the caller can fall back to
    /// `getAllListings`.
    func getListings(for channels: [Channel], in window: DateInterval, profileId: Int?) async throws -> [Int: [Program]]? {
        guard !config.isDemoMode, !useOutputEndpoints else { return nil }
        if !isAuthenticated {
            try await authenticate()
        }
        guard !useOutputEndpoints else { return nil }
        if gridWindowSupport == nil {
            _ = try await probeGridWindowSupport()
        }
        guard gridWindowSupport == true else { return nil }
        guard let url = DispatcharrGridWindow.url(baseURL: baseURL, window: window, profileId: profileId) else {
            throw PVRClientError.invalidResponse
        }

        // The grid is streamed, so a server-side failure mid-response arrives
        // as a truncated body under a 200. Ask once more before giving up on
        // this window; the caller keeps whatever it already has.
        for attempt in 1...2 {
            let data = try await authenticatedRequestData(url)
            do {
                let grid = try await mapGrid(data, checking: window)
                guard grid.respectsWindow else {
                    print("[Dispatcharr] Grid ignored the requested window, using full listings instead")
                    gridWindowSupport = false
                    return nil
                }
                return grid.listings
            } catch is DecodingError {
                print("[Dispatcharr] Grid response was truncated (attempt \(attempt)/2)")
            }
        }
        throw PVRClientError.invalidResponse
    }

    /// Full-EPG download from `/api/epg/programs/`. Legacy path, used only
    /// when `getListings(for:in:profileId:)` reports windows as unavailable.
    func getAllListings(for channels: [Channel]) async throws -> [Int: [Program]] {
        guard !config.isDemoMode else { return DemoDataProvider.allListings(for: channels) }
        if useOutputEndpoints {
            return try await getAllListingsFromEPG(channels: channels)
        }

        if !isAuthenticated {
            try await authenticate()
        }

        guard let url = URL(string: "\(baseURL)/api/epg/programs/?page_size=50000") else {
            throw PVRClientError.invalidResponse
        }

        let allPrograms: [DispatcharrProgram] = try await fetchAllPages(url, maxPages: 50)


        let tvgMap = tvgIdToChannelIds
        let epgDataMap = epgDataIdToChannelIds
        let result = await Task.detached(priority: .userInitiated) {
            DispatcharrEPGProgramMapper.map(
                programs: allPrograms,
                tvgIdToChannelIds: tvgMap,
                epgDataIdToChannelIds: epgDataMap,
                sortByStart: false
            )
        }.value

        return result
    }

    /// Body of the first-paint grid request. While window support is unknown
    /// this is also where it gets settled, at no cost to an older server: its
    /// answer to the probe is the default window, i.e. this very payload.
    private func fastGridData(profileId: Int?) async throws -> Data {
        if gridWindowSupport == nil, let defaultWindowBody = try await probeGridWindowSupport() {
            return defaultWindowBody
        }
        // `channel_profile_id` arrived with the windowed grid.
        let profile = gridWindowSupport == true ? profileId : nil
        guard let url = DispatcharrGridWindow.url(baseURL: baseURL, window: nil, profileId: profile) else {
            throw PVRClientError.invalidResponse
        }
        return try await authenticatedRequestData(url)
    }

    /// Settles `gridWindowSupport` by asking for a window that ends before it
    /// starts. A server that understands `start`/`end` rejects it with a 400
    /// before touching the database; an older one ignores both and answers
    /// its default window, whose body is returned so it isn't wasted.
    /// Concurrent callers share one request.
    private func probeGridWindowSupport() async throws -> Data? {
        if let running = gridWindowProbe {
            return try await running.value
        }
        let task = Task { () -> Data? in
            guard let url = DispatcharrGridWindow.probeURL(baseURL: self.baseURL) else {
                throw PVRClientError.invalidResponse
            }
            let (data, response) = try await self.authenticatedResponse(
                url,
                expectedStatusCodes: [DispatcharrGridWindow.rejectedWindowStatus]
            )
            guard let supported = DispatcharrGridWindow.supportsWindows(probeStatus: response.statusCode) else {
                throw PVRClientError.apiError("HTTP \(response.statusCode): EPG grid unavailable")
            }
            try Task.checkCancellation()
            self.gridWindowSupport = supported
            print("[Dispatcharr] Windowed EPG grid \(supported ? "supported" : "not supported, using /api/epg/programs/")")
            return supported ? nil : data
        }
        gridWindowProbe = task
        defer {
            if gridWindowProbe == task { gridWindowProbe = nil }
        }
        return try await task.value
    }

    /// Decodes a grid body and maps it onto channels, off the main actor.
    /// With `window`, also reports whether the server kept to it.
    private func mapGrid(
        _ data: Data,
        checking window: DateInterval? = nil
    ) async throws -> (listings: [Int: [Program]], respectsWindow: Bool) {
        let tvgMap = tvgIdToChannelIds
        let epgDataMap = epgDataIdToChannelIds
        return try await Task.detached(priority: .userInitiated) {
            let programs = try JSONDecoder().decode(EPGGridResponse.self, from: data).data
            if let window, !DispatcharrGridWindow.respectsWindow(programs, window: window) {
                return ([:], false)
            }
            let listings = DispatcharrEPGProgramMapper.map(
                programs: programs,
                tvgIdToChannelIds: tvgMap,
                epgDataIdToChannelIds: epgDataMap,
                sortByStart: true
            )
            return (listings, true)
        }.value
    }

    // MARK: - Recordings

    func getAllRecordings() async throws -> (completed: [Recording], recording: [Recording], scheduled: [Recording]) {
        guard !config.isDemoMode else { return DemoDataProvider.recordings() }
        if useOutputEndpoints { return ([], [], []) }
        guard let url = URL(string: "\(baseURL)/api/channels/recordings/") else {
            throw PVRClientError.invalidResponse
        }

        let items: [DispatcharrRecording] = try await fetchAllPages(url)
        recordingIdToPlaybackPath = Dictionary(
            uniqueKeysWithValues: items.compactMap { item in
                guard let path = item.customProperties?.fileURL?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !path.isEmpty else {
                    return nil
                }
                return (item.id, path)
            }
        )
        let positions = RecordingPositionStore.load()
        let recordings = items.map { $0.toRecording(positions: positions) }

        var completed: [Recording] = []
        var active: [Recording] = []
        var scheduled: [Recording] = []

        let now = Date()
        for recording in recordings {
            if let endDate = recording.endDate, endDate < now {
                completed.append(recording)
            } else if let startDate = recording.startDate, startDate <= now,
                      let endDate = recording.endDate, endDate > now {
                active.append(recording)
            } else {
                scheduled.append(recording)
            }
        }

        return (completed, active, scheduled)
    }

    func scheduleRecording(eventId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleRecording(eventId: eventId); return }
        let program = try await fetchProgramDetails(eventId: eventId)
        let channelId = try resolveChannelId(for: program, fallbackChannelId: nil)
        try await createRecording(
            startTime: program.startTime,
            endTime: program.endTime,
            channelId: channelId,
            programRef: DispatcharrProgramRef(
                id: program.idWasSynthetic ? nil : program.id,
                startTime: program.startTime,
                endTime: program.endTime,
                title: program.title,
                subTitle: program.subTitle,
                description: program.description,
                tvgId: program.tvgId,
                bannerURL: program.bannerURL
            )
        )
    }

    func scheduleRecording(program: Program, channel: Channel?) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleRecording(eventId: program.id); return }
        let fallbackChannelId = channel?.id ?? program.channelId

        do {
            let fetched = try await fetchProgramDetails(eventId: program.id)
            let channelId = try resolveChannelId(for: fetched, fallbackChannelId: fallbackChannelId)
            try await createRecording(
                startTime: fetched.startTime,
                endTime: fetched.endTime,
                channelId: channelId,
                programRef: DispatcharrProgramRef(
                    id: fetched.idWasSynthetic ? nil : fetched.id,
                    startTime: fetched.startTime,
                    endTime: fetched.endTime,
                    title: fetched.title,
                    subTitle: fetched.subTitle,
                    description: fetched.description,
                    tvgId: fetched.tvgId,
                    bannerURL: fetched.bannerURL
                )
            )
        } catch {
            guard shouldFallbackToProgramContext(error), let fallbackChannelId else {
                throw error
            }
            try await createRecording(
                startTime: Self.iso8601String(fromUnix: program.start),
                endTime: Self.iso8601String(fromUnix: program.end),
                channelId: fallbackChannelId,
                programRef: DispatcharrProgramRef(
                    id: nil,
                    startTime: Self.iso8601String(fromUnix: program.start),
                    endTime: Self.iso8601String(fromUnix: program.end),
                    title: program.name,
                    subTitle: program.subtitle,
                    description: program.desc,
                    tvgId: nil,
                    bannerURL: program.bannerURL
                )
            )
        }
    }

    func scheduleSeriesRecording(eventId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleSeriesRecording(eventId: eventId); return }
        try await scheduleSeriesRecording(eventId: eventId, mode: "new")
    }

    func scheduleSeriesRecording(eventId: Int, mode: String) async throws {
        guard !config.isDemoMode else { DemoDataProvider.scheduleSeriesRecording(eventId: eventId); return }

        let normalizedMode = mode.lowercased()
        guard normalizedMode == "new" || normalizedMode == "all" else {
            throw PVRClientError.apiError("Unsupported series mode '\(mode)'. Expected 'new' or 'all'.")
        }

        let program = try await fetchProgramDetails(eventId: eventId)
        let rawTitle = program.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = SeriesInfo.parse(
            name: rawTitle,
            subtitle: program.subTitle,
            desc: program.description
        )?.seriesName ?? rawTitle
        guard !title.isEmpty else {
            throw PVRClientError.apiError("Series rule requires a valid title")
        }

        let resolvedTvgId: String? = {
            if let tvgId = program.tvgId?.trimmingCharacters(in: .whitespacesAndNewlines),
               !tvgId.isEmpty {
                return tvgId
            }
            if let channelId = program.channel {
                return tvgIdToChannelIds.first(where: { $0.value.contains(channelId) })?.key
            }
            return nil
        }()

        guard let tvgId = resolvedTvgId, !tvgId.isEmpty else {
            throw PVRClientError.apiError("Series rule requires tvg_id for this channel")
        }

        guard let url = URL(string: "\(baseURL)/api/channels/series-rules/") else {
            throw PVRClientError.invalidResponse
        }

        let request = DispatcharrSeriesRuleRequest(
            mode: normalizedMode,
            title: title,
            tvgId: tvgId
        )
        let body = try JSONEncoder().encode(request)
        if let payload = Self.debugJSONString(from: body) {
            print("[Dispatcharr][SeriesRule][Request] POST /api/channels/series-rules/ payload=\(payload)")
        }
        let data = try await authenticatedRequestData(url, method: "POST", body: body)
        if let responseBody = Self.debugJSONString(from: data) {
            print("[Dispatcharr][SeriesRule][Response] POST /api/channels/series-rules/ body=\(responseBody)")
        }
        if let response: DispatcharrSeriesRulesResponse = try? await Self.decodeOffMainActor(data),
           response.success == false {
            throw PVRClientError.apiError("Series rule was not created")
        }

        // Dispatcharr requires an evaluate pass to materialize matching scheduled recordings.
        let evaluateResponse = try await evaluateSeriesRules(tvgId: tvgId, expectedTitle: title)

        // In ALL mode, ensure at least the currently selected program is scheduled immediately.
        if normalizedMode == "all", !didCreateScheduledRecording(from: evaluateResponse, expectedTitle: title) {
            try await scheduleRecording(eventId: eventId)
        }
    }

    func cancelSeriesRecording(recurringId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.cancelSeriesRecording(recurringId: recurringId); return }

        if let rule = seriesRuleIndex[recurringId],
           let title = rule.title,
           let tvgId = rule.tvgId {
            try await deleteSeriesRule(
                mode: (rule.mode ?? "new"),
                title: title,
                tvgId: tvgId
            )
            return
        }

        // Refresh mapping once and retry cancellation by rule ID.
        _ = try? await getRecurringRecordings()
        if let rule = seriesRuleIndex[recurringId],
           let title = rule.title,
           let tvgId = rule.tvgId {
            try await deleteSeriesRule(
                mode: (rule.mode ?? "new"),
                title: title,
                tvgId: tvgId
            )
            return
        }

        // Last-resort fallback for legacy behavior
        try await cancelRecording(recordingId: recurringId)
    }

    func getRecurringRecordings() async throws -> [RecurringRecording] {
        guard !config.isDemoMode else { return DemoDataProvider.recurringRecordings() }
        guard let url = URL(string: "\(baseURL)/api/channels/series-rules/") else {
            throw PVRClientError.invalidResponse
        }

        let data = try await authenticatedRequestData(url)
        let response: DispatcharrSeriesRulesResponse = try await Self.decodeOffMainActor(data)
        let rules = response.rules ?? []
        seriesRuleIndex.removeAll(keepingCapacity: true)

        var recurrings: [RecurringRecording] = []
        recurrings.reserveCapacity(rules.count)

        for rule in rules {
            guard let title = rule.title?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !title.isEmpty,
                  let tvgId = rule.tvgId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !tvgId.isEmpty else { continue }

            let mode = (rule.mode ?? "new").lowercased()
            let recurringId = Self.syntheticSeriesRuleID(mode: mode, title: title, tvgId: tvgId)
            seriesRuleIndex[recurringId] = rule

            recurrings.append(
                RecurringRecording(
                    id: recurringId,
                    name: title,
                    channelID: tvgIdToChannelIds[tvgId]?.first,
                    channel: nil,
                    enabled: response.success ?? true
                )
            )
        }

        return recurrings
    }

    func cancelRecording(recordingId: Int) async throws {
        guard !config.isDemoMode else { DemoDataProvider.cancelRecording(recordingId: recordingId); return }
        guard let url = URL(string: "\(baseURL)/api/channels/recordings/\(recordingId)/") else {
            throw PVRClientError.invalidResponse
        }

        try await authenticatedRequestNoContent(url, method: "DELETE")
    }

    func setRecordingPosition(recordingId: Int, positionSeconds: Int) async throws {
        guard !config.isDemoMode else { return }
        // Dispatcharr doesn't track playback positions, so they live in a
        // store synced between this user's devices through iCloud (#183),
        // and through the server's app data where it has it (#199).
        var positions = RecordingPositionStore.load()
        positions.set(recordingId: recordingId, position: positionSeconds)
        positions.save()
    }

    // MARK: - App data (#199)

    var appDataSyncAllowed: Bool {
        config.isConfigured && !config.isDemoMode
    }

    func appDataResponse(key: String?, method: String, body: Data?) async throws -> (data: Data, status: Int) {
        guard let url = DispatcharrAppData.url(baseURL: baseURL, key: key) else {
            throw PVRClientError.invalidResponse
        }
        // A key that holds nothing yet answers 404; that's not a failure.
        let (data, response) = try await authenticatedResponse(
            url, method: method, body: body, expectedStatusCodes: [404]
        )
        return (data, response.statusCode)
    }

    private func fetchProgramDetails(eventId: Int) async throws -> DispatcharrProgram {
        guard let programURL = URL(string: "\(baseURL)/api/epg/programs/\(eventId)/") else {
            throw PVRClientError.invalidResponse
        }
        return try await authenticatedRequest(programURL)
    }

    private func resolveChannelId(for program: DispatcharrProgram, fallbackChannelId: Int?) throws -> Int {
        if let directId = program.channel {
            return directId
        }
        if let tvgId = program.tvgId, let mappedId = tvgIdToChannelIds[tvgId]?.first {
            return mappedId
        }
        if let fallbackChannelId {
            return fallbackChannelId
        }
        throw PVRClientError.apiError("Cannot determine channel for this program")
    }

    private func createRecording(startTime: String, endTime: String, channelId: Int, programRef: DispatcharrProgramRef?) async throws {
        guard let url = URL(string: "\(baseURL)/api/channels/recordings/") else {
            throw PVRClientError.invalidResponse
        }

        let recordingRequest = DispatcharrRecordingRequest(
            startTime: startTime,
            endTime: endTime,
            channel: channelId,
            customProperties: DispatcharrCustomProperties(program: programRef)
        )
        let body = try JSONEncoder().encode(recordingRequest)
        let data = try await authenticatedRequestData(url, method: "POST", body: body)
        let _: DispatcharrRecording? = try? await Self.decodeOffMainActor(data)
    }

    private func shouldFallbackToProgramContext(_ error: Error) -> Bool {
        if case let PVRClientError.apiError(message) = error {
            let lowercased = message.lowercased()
            return lowercased.contains("no programdata matches") ||
                lowercased.contains("cannot determine channel")
        }
        if case PVRClientError.invalidResponse = error {
            return true
        }
        return false
    }

    private nonisolated static func iso8601String(fromUnix timestamp: Int) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }

    private func evaluateSeriesRules(tvgId: String, expectedTitle: String) async throws -> DispatcharrSeriesRulesEvaluateResponse? {
        guard let url = URL(string: "\(baseURL)/api/channels/series-rules/evaluate/") else {
            throw PVRClientError.invalidResponse
        }

        let request = DispatcharrSeriesRulesEvaluateRequest(tvgId: tvgId)
        let body = try JSONEncoder().encode(request)
        if let payload = Self.debugJSONString(from: body) {
            print("[Dispatcharr][SeriesRule][Request] POST /api/channels/series-rules/evaluate/ payload=\(payload)")
        }
        let data = try await authenticatedRequestData(url, method: "POST", body: body)
        if let responseBody = Self.debugJSONString(from: data) {
            print("[Dispatcharr][SeriesRule][Response] POST /api/channels/series-rules/evaluate/ body=\(responseBody)")
        }

        guard let response: DispatcharrSeriesRulesEvaluateResponse = try? await Self.decodeOffMainActor(data) else {
            return nil
        }
        guard response.success != false else {
            throw PVRClientError.apiError("Series rule evaluation failed")
        }

        _ = expectedTitle
        return response
    }

    private func didCreateScheduledRecording(from response: DispatcharrSeriesRulesEvaluateResponse?, expectedTitle: String) -> Bool {
        guard let response else { return false }
        if (response.scheduled ?? 0) > 0 { return true }
        guard let details = response.details, !details.isEmpty else { return false }

        let expected = expectedTitle.lowercased()
        if details.contains(where: { ($0.title?.lowercased() == expected) && (($0.created ?? 0) > 0) }) {
            return true
        }
        return details.contains(where: { ($0.created ?? 0) > 0 })
    }

    private func deleteSeriesRule(mode: String, title: String, tvgId: String) async throws {
        let request = DispatcharrSeriesRuleRequest(
            mode: mode.lowercased(),
            title: title,
            tvgId: tvgId
        )
        let body = try JSONEncoder().encode(request)

        let attempts: [(path: String, method: String)] = [
            ("/api/channels/series-rules/", "DELETE"),
            ("/api/channels/series-rules/delete/", "POST"),
            ("/api/channels/series-rules/remove/", "POST")
        ]

        var lastError: Error?
        for attempt in attempts {
            do {
                guard let url = URL(string: "\(baseURL)\(attempt.path)") else {
                    throw PVRClientError.invalidResponse
                }
                if let payload = Self.debugJSONString(from: body) {
                    print("[Dispatcharr][SeriesRule][Request] \(attempt.method) \(attempt.path) payload=\(payload)")
                }
                let data = try await authenticatedRequestData(url, method: attempt.method, body: body)
                if let responseBody = Self.debugJSONString(from: data) {
                    print("[Dispatcharr][SeriesRule][Response] \(attempt.method) \(attempt.path) body=\(responseBody)")
                }
                return
            } catch {
                lastError = error
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                print("[Dispatcharr][SeriesRule][Error] \(attempt.method) \(attempt.path) error=\(message)")
            }
        }

        throw lastError ?? PVRClientError.apiError("Failed to delete series rule")
    }

    private nonisolated static func debugJSONString(from data: Data) -> String? {
        guard !data.isEmpty else { return "{}" }
        if let object = try? JSONSerialization.jsonObject(with: data),
           JSONSerialization.isValidJSONObject(object),
           let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted]),
           let text = String(data: pretty, encoding: .utf8) {
            return text.replacingOccurrences(of: "\n", with: " ")
        }
        return String(data: data, encoding: .utf8)
    }

    private nonisolated static func syntheticSeriesRuleID(mode: String, title: String, tvgId: String) -> Int {
        // Stable FNV-1a 32-bit hash for deterministic IDs across launches.
        let key = "\(mode.lowercased())|\(title.lowercased())|\(tvgId.lowercased())"
        var hash: UInt32 = 0x811C9DC5
        for byte in key.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 0x01000193
        }
        return Int(hash & 0x7FFF_FFFF)
    }

    // MARK: - Streaming URLs

    func liveStreamURL(channelId: Int) async throws -> URL {
        streamQualityNotice = nil
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }

        // Free the previous channel's HLS session before opening another (#193).
        await stopLiveStream()

        let baseStreamURL = try baseLiveStreamURL(channelId: channelId)

        // Output Profile (#161): validated against the server's active list on
        // every play so a deleted or deactivated profile degrades to the
        // original stream with a visible reason instead of a silent no-op.
        let resolution = await resolveOutputProfile(selectedId: UserPreferences.load().outputProfileId)
        if let notice = resolution.notice {
            streamQualityNotice = notice
            logNetworkEvent(NetworkEvent(
                timestamp: Date(),
                method: "GET",
                path: "/proxy/ts/stream (output profile fallback)",
                statusCode: nil,
                isSuccess: false,
                durationMs: 0,
                responseSize: 0,
                errorDetail: notice
            ))
        }
        let profiledURL = DispatcharrOutputProfile.applying(profileId: resolution.profileId, to: baseStreamURL)

        // Live TV format (#193), only on servers with HLS output: older ones
        // keep exactly the URLs they always got.
        guard await ensureHLSSupportProbed() == true else { return profiledURL }
        let format = await resolvedLiveStreamFormat()
        let formattedURL = DispatcharrHLS.applying(format: format, to: profiledURL)
        guard format == .hls else { return formattedURL }
        return await openHLSSession(at: formattedURL)
    }

    /// The format to ask for now: Auto looks at the current network, Server
    /// default at what Dispatcharr would pick (#204).
    private func resolvedLiveStreamFormat() async -> LiveStreamFormat {
        let choice = UserPreferences.load().liveStreamFormat
        var serverChoice: LiveStreamFormat?
        if choice == .serverDefault {
            serverChoice = serverOutputFormat
            if serverChoice == nil {
                serverChoice = await refreshServerOutputFormat()
            }
        }
        return DispatcharrLiveFormat.resolve(
            choice,
            onExpensiveNetwork: networkPath.isExpensive,
            serverChoice: serverChoice
        )
    }

    /// Reads the user's Output Format override and the server default, and
    /// caches what they resolve to. nil when either can't be read, which
    /// plays MPEG-TS until the next try.
    @discardableResult
    func refreshServerOutputFormat() async -> LiveStreamFormat? {
        guard config.isConfigured, !config.isDemoMode,
              let meURL = URL(string: "\(baseURL)/api/accounts/users/me/"),
              let settingsURL = URL(string: "\(baseURL)/api/core/settings/") else { return nil }
        do {
            let user: DispatcharrUserOutputFormat = try await authenticatedRequest(meURL)
            let settings: [DispatcharrCoreSetting] = try await fetchAllPages(settingsURL)
            let serverDefault = settings.first { $0.key == DispatcharrCoreSetting.streamSettingsKey }?.defaultOutputFormat
            let format = DispatcharrLiveFormat.serverChoice(userOverride: user.outputFormat, serverDefault: serverDefault)
            serverOutputFormat = format
            return format
        } catch {
            print("[Dispatcharr] Server output format unavailable: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - HLS live output (#193)

    /// Probes once per server whether it has HLS output, and whether this
    /// user may stop HLS sessions. nil when the answer couldn't be read.
    @discardableResult
    func ensureHLSSupportProbed() async -> Bool? {
        if let hlsOutputSupported { return hlsOutputSupported }
        guard config.isConfigured, !config.isDemoMode else { return nil }
        // Streamer-level XC accounts have no REST token to stop a session with.
        if useOutputEndpoints && accessToken == nil {
            hlsOutputSupported = false
            return false
        }
        if let hlsProbe { return await hlsProbe.value }
        let probe = Task { () -> Bool? in
            guard let url = DispatcharrHLS.probeURL(baseURL: self.baseURL),
                  let answer = try? await self.authenticatedResponse(url, expectedStatusCodes: [403, 404, 405]) else {
                return nil
            }
            return DispatcharrHLS.supportsHLS(probeStatus: answer.1.statusCode)
        }
        hlsProbe = probe
        let supported = await probe.value
        if hlsProbe == probe {
            hlsProbe = nil
            if let supported {
                hlsOutputSupported = supported
                print("[Dispatcharr] HLS live output \(supported ? "available" : "not available")")
            }
        }
        return supported
    }

    /// Asks for `url` without following the redirect, so the session token
    /// can be read off it, and returns the playlist for the player. Anything
    /// unexpected plays MPEG-TS instead, with a notice saying why.
    private func openHLSSession(at url: URL) async -> URL {
        let mpegtsURL = DispatcharrHLS.applying(format: .mpegts, to: url)
        let result: DispatcharrHLS.OpenResult
        do {
            let response = try await unredirectedStreamResponse(url)
            result = DispatcharrHLS.openResult(
                status: response.statusCode,
                location: response.value(forHTTPHeaderField: "Location"),
                tokenHeader: response.value(forHTTPHeaderField: DispatcharrHLS.sessionTokenHeader)
            )
        } catch {
            noteHLSFallback("HLS couldn't be started (\(error.localizedDescription)). Playing MPEG-TS instead.")
            return mpegtsURL
        }
        switch result {
        case .session(let token, let location):
            guard let playlist = makeAbsoluteURL(from: location) else {
                noteHLSFallback("HLS couldn't be started. Playing MPEG-TS instead.")
                return mpegtsURL
            }
            activeHLSToken = token
            activeHLSPlaylist = playlist
            return playlist
        case .redirect(let location):
            return makeAbsoluteURL(from: location) ?? mpegtsURL
        case .streaming:
            noteHLSFallback("The server sent MPEG-TS instead of HLS.")
            return mpegtsURL
        case .failed(let status):
            noteHLSFallback("HLS isn't available for this channel right now (HTTP \(status)). Playing MPEG-TS instead.")
            return mpegtsURL
        }
    }

    private func noteHLSFallback(_ notice: String) {
        streamQualityNotice = [streamQualityNotice, notice].compactMap { $0 }.joined(separator: " ")
        logNetworkEvent(NetworkEvent(
            timestamp: Date(),
            method: "GET",
            path: "/proxy/ts/stream (HLS fallback)",
            statusCode: nil,
            isSuccess: false,
            durationMs: 0,
            responseSize: 0,
            errorDetail: notice
        ))
    }

    /// The first response to a live stream request, with redirects left
    /// unfollowed and the body never read, after one sign-in retry on 401.
    private func unredirectedStreamResponse(_ url: URL) async throws -> HTTPURLResponse {
        for attempt in 0..<2 {
            if !isAuthenticated {
                try await authenticate()
            }
            var request = URLRequest(url: url)
            for (field, value) in streamAuthHeaders() {
                request.setValue(value, forHTTPHeaderField: field)
            }
            let (bytes, response) = try await session.bytes(for: request, delegate: DispatcharrNoRedirectDelegate())
            // Stop here: a redirect has nothing to read, and a stream never ends.
            bytes.task.cancel()
            guard let httpResponse = response as? HTTPURLResponse else {
                throw PVRClientError.invalidResponse
            }
            guard httpResponse.statusCode == 401, attempt == 0 else { return httpResponse }
            if useApiKeyAuth {
                isAuthenticated = false
            } else {
                do {
                    try await refreshAccessToken()
                } catch {
                    DispatcharrSessionStore.clear()
                    isAuthenticated = false
                }
            }
        }
        throw PVRClientError.sessionExpired
    }

    func stopLiveStream(openedAt url: URL) async {
        guard url == activeHLSPlaylist else { return }
        await stopLiveStream()
    }

    /// Stops the HLS session the last live URL opened, so the server frees
    /// the connection now rather than when it notices the player stopped
    /// polling. Best-effort; a 404 means it was already gone.
    private func stopLiveStream() async {
        guard let token = activeHLSToken else { return }
        activeHLSToken = nil
        activeHLSPlaylist = nil
        guard let url = DispatcharrHLS.sessionURL(baseURL: baseURL, token: token) else { return }
        _ = try? await authenticatedResponse(url, method: "DELETE", expectedStatusCodes: [404])
    }

    /// The live URL before any output-profile query is applied — the exact
    /// URLs the app used before #161.
    private func baseLiveStreamURL(channelId: Int) throws -> URL {
        if useOutputEndpoints {
            // XC credentials: use /live/{user}/{pass}/{id}
            if !config.password.isEmpty && !config.username.isEmpty && config.apiKey.isEmpty {
                let encodedPass = config.password.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? config.password
                guard let url = URL(string: "\(baseURL)/live/\(config.username)/\(encodedPass)/\(channelId)") else {
                    throw PVRClientError.invalidResponse
                }
                return url
            }
            // API key: use proxy UUID (already populated from M3U)
            guard let uuid = channelIdToUUID[channelId] else {
                throw PVRClientError.apiError("No stream UUID for channel \(channelId)")
            }
            guard let url = URL(string: "\(baseURL)/proxy/ts/stream/\(uuid)") else {
                throw PVRClientError.invalidResponse
            }
            return url
        }

        guard let uuid = channelIdToUUID[channelId] else {
            throw PVRClientError.apiError("No stream UUID for channel \(channelId)")
        }

        // Proxy stream uses channel UUID, no auth needed (HDHR-compatible endpoint)
        guard let url = URL(string: "\(baseURL)/proxy/ts/stream/\(uuid)") else {
            throw PVRClientError.invalidResponse
        }

        return url
    }

    // MARK: - Output Profiles (#161)

    /// Fetches the server's Output Profiles, keeping only active ones, and
    /// caches them. Throws when the endpoint can't be read (older Dispatcharr,
    /// or an account without API access) so callers can distinguish that from
    /// an empty list.
    @discardableResult
    func getOutputProfiles() async throws -> [DispatcharrOutputProfile] {
        guard !config.isDemoMode || config.isMockServer else {
            outputProfiles = []
            return []
        }
        // Streamer-level XC accounts have no REST token to call the API with.
        if useOutputEndpoints && accessToken == nil {
            throw PVRClientError.apiError("Output profiles need API access")
        }
        guard let url = URL(string: "\(baseURL)/api/core/outputprofiles/") else {
            throw PVRClientError.invalidResponse
        }
        let all: [DispatcharrOutputProfile] = try await fetchAllPages(url)
        let active = all.filter(\.isActive)
        outputProfiles = active
        return active
    }

    /// Ensures the profile cache is populated, fetching if needed. Failures are
    /// swallowed: the picker then shows only Original, and playback falls back.
    func ensureOutputProfilesLoaded() async {
        guard outputProfiles == nil else { return }
        _ = try? await getOutputProfiles()
    }

    /// Matches the saved choice against the server's active profiles,
    /// refreshing the cache when the saved id isn't in it (a profile created
    /// since the last fetch should work without a relaunch).
    private func resolveOutputProfile(selectedId: Int?) async -> DispatcharrOutputProfile.Resolution {
        guard let selectedId else { return .original }
        if outputProfiles?.contains(where: { $0.id == selectedId }) != true {
            _ = try? await getOutputProfiles()
        }
        return DispatcharrOutputProfile.resolve(selectedId: selectedId, available: outputProfiles)
    }

    func clearStreamQualityNotice() {
        streamQualityNotice = nil
    }

    func recordingStreamURL(recordingId: Int) async throws -> URL {
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }
        if !isAuthenticated {
            try await authenticate()
        }

        if let cachedPath = recordingIdToPlaybackPath[recordingId],
           let cachedURL = makeAbsoluteURL(from: cachedPath) {
            return cachedURL
        }

        if let detailsURL = URL(string: "\(baseURL)/api/channels/recordings/\(recordingId)/") {
            do {
                let details: DispatcharrRecording = try await authenticatedRequest(detailsURL)
                if let path = details.customProperties?.fileURL?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !path.isEmpty,
                   let resolved = makeAbsoluteURL(from: path) {
                    recordingIdToPlaybackPath[recordingId] = path
                    return resolved
                }
            } catch {
                // Fall back to /file/ endpoint below.
            }
        }

        guard let url = URL(string: "\(baseURL)/api/channels/recordings/\(recordingId)/file/") else {
            throw PVRClientError.invalidResponse
        }

        return url
    }

    private func makeAbsoluteURL(from pathOrURL: String) -> URL? {
        if let url = URL(string: pathOrURL), url.scheme != nil {
            return config.routedServerURL(url, activeBaseURL: baseURL)
        }
        let normalized = pathOrURL.hasPrefix("/") ? pathOrURL : "/\(pathOrURL)"
        guard let base = URL(string: baseURL) else { return nil }
        return URL(string: normalized, relativeTo: base)?.absoluteURL
    }

    func streamAuthHeaders() -> [String: String] {
        guard let token = accessToken else { return [:] }
        if useApiKeyAuth {
            return ["X-API-Key": token]
        }
        return ["Authorization": "Bearer \(token)"]
    }

    func channelIconURL(channelId: Int) throws -> URL? {
        guard !config.isDemoMode else { return DemoDataProvider.channelIconURL(channelId: channelId) }
        if let urlString = channelLogoURLs[channelId], let url = URL(string: urlString) {
            return config.routedServerURL(url, activeBaseURL: baseURL)
        }
        guard let logoId = channelIdToLogoId[channelId],
              let token = accessToken else { return nil }
        if useApiKeyAuth {
            return URL(string: "\(baseURL)/api/channels/logos/\(logoId)/cache/?api_key=\(token)")
        }
        return URL(string: "\(baseURL)/api/channels/logos/\(logoId)/cache/?token=\(token)")
    }

    func recordingArtworkURL(recordingId: Int, fanart: Bool) -> URL? {
        guard !config.isDemoMode else { return DemoDataProvider.recordingArtworkURL(recordingId: recordingId, fanart: fanart) }
        return nil
    }

    // MARK: - VOD (#17)

    func getVODCounts() async throws -> VODCounts {
        guard !config.isDemoMode else { return DemoVODLibrary.counts }
        // Streamer (output/XC) sign-ins have no access to the REST VOD API.
        guard !useOutputEndpoints else { return .none }
        async let movies = vodCountResult(.movies)
        async let series = vodCountResult(.series)
        let (movieResult, seriesResult) = await (movies, series)
        // One kind can be switched off on the server; only a failure of both
        // is reported, so the caller keeps what it knew.
        if case .failure(let error) = movieResult, case .failure = seriesResult {
            throw error
        }
        return VODCounts(movies: (try? movieResult.get()) ?? 0, series: (try? seriesResult.get()) ?? 0)
    }

    private func vodCountResult(_ kind: VODKind) async -> Result<Int, Error> {
        do {
            return .success(try await vodCount(kind))
        } catch {
            return .failure(error)
        }
    }

    private func vodCount(_ kind: VODKind) async throws -> Int {
        guard let url = DispatcharrVODRequest.listURL(baseURL: baseURL, kind: kind, page: 1, pageSize: 1) else {
            throw PVRClientError.invalidResponse
        }
        let response: DispatcharrListResponse<VODItem> = try await authenticatedRequest(url)
        return response.count ?? response.allItems.count
    }

    func getVODCategories(kind: VODKind) async throws -> [VODCategory] {
        guard !config.isDemoMode else { return DemoVODLibrary.categories(kind: kind) }
        guard let url = DispatcharrVODRequest.categoriesURL(baseURL: baseURL, kind: kind) else {
            throw PVRClientError.invalidResponse
        }
        let categories: [VODCategory] = try await fetchAllPages(url)
        return categories
            .filter { $0.categoryType == kind.categoryType && $0.isEnabled }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func getVODItems(kind: VODKind, page: Int, pageSize: Int, search: String?, category: String?) async throws -> VODPage {
        guard !config.isDemoMode else {
            return DemoVODLibrary.page(kind: kind, page: page, pageSize: pageSize, search: search, category: category)
        }
        guard let url = DispatcharrVODRequest.listURL(
            baseURL: baseURL, kind: kind, page: page, pageSize: pageSize, search: search, category: category
        ) else {
            throw PVRClientError.invalidResponse
        }
        let response: DispatcharrListResponse<VODItem> = try await authenticatedRequest(url)
        let items = response.allItems.map { $0.stamped(kind) }
        let total = response.count ?? items.count
        return VODPage(
            items: items,
            totalCount: total,
            hasMore: !items.isEmpty && max(page, 1) * min(max(pageSize, 1), DispatcharrVODRequest.maxPageSize) < total
        )
    }

    func getVODMovieDetail(id: Int) async throws -> VODMovieDetail {
        if config.isDemoMode {
            guard let detail = DemoVODLibrary.movieDetail(id: id) else { throw PVRClientError.invalidResponse }
            return detail
        }
        guard let url = DispatcharrVODRequest.movieDetailURL(baseURL: baseURL, id: id) else {
            throw PVRClientError.invalidResponse
        }
        return try await authenticatedRequest(url)
    }

    func getVODSeriesDetail(id: Int) async throws -> VODSeriesDetail {
        if config.isDemoMode {
            guard let detail = DemoVODLibrary.seriesDetail(id: id) else { throw PVRClientError.invalidResponse }
            return detail
        }
        guard let url = DispatcharrVODRequest.seriesDetailURL(baseURL: baseURL, id: id) else {
            throw PVRClientError.invalidResponse
        }
        return try await authenticatedRequest(url)
    }

    func getVODStreams(kind: VODKind, id: Int) async throws -> [VODStream] {
        guard !config.isDemoMode else { return [] }
        guard let url = DispatcharrVODRequest.streamsURL(baseURL: baseURL, kind: kind, id: id) else {
            throw PVRClientError.invalidResponse
        }
        return try await authenticatedRequest(url)
    }

    func vodMovieStreamURL(uuid: String, stream: VODStream?) throws -> URL {
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }
        guard let url = DispatcharrVODRequest.movieStreamURL(baseURL: baseURL, uuid: uuid, stream: stream) else {
            throw PVRClientError.invalidResponse
        }
        return url
    }

    func vodEpisodeStreamURL(uuid: String, stream: VODStream?) throws -> URL {
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }
        guard let url = DispatcharrVODRequest.episodeStreamURL(baseURL: baseURL, uuid: uuid, stream: stream) else {
            throw PVRClientError.invalidResponse
        }
        return url
    }

    func vodImageURL(_ reference: String?) -> URL? {
        guard let reference = reference?.trimmingCharacters(in: .whitespacesAndNewlines), !reference.isEmpty else {
            return nil
        }
        guard !config.isDemoMode else { return DemoVODLibrary.imageURL(named: reference) }
        return makeAbsoluteURL(from: reference)
    }

    // MARK: - Proxy Status

    func getProxyStatus() async throws -> ProxyStatusResponse {
        guard !config.isDemoMode else { return ProxyStatusResponse(count: 0, channels: []) }
        if useOutputEndpoints { return ProxyStatusResponse(count: 0, channels: []) }
        guard let url = URL(string: "\(baseURL)/proxy/ts/status") else {
            throw PVRClientError.invalidResponse
        }
        return try await authenticatedRequest(url)
    }

    // MARK: - Catch-up / Timeshift (#119)

    /// Mint a catch-up (timeshift) playback session for the given
    /// channel UUID and programme start. Returns the server's
    /// response, which contains the relative `playback_url` that
    /// the caller resolves via `CatchupService.playbackURL(for:)`.
    /// Spec: issue #119's pinned comment + Dispatcharr commit
    /// 223dff33.
    ///
    /// Error responses:
    ///   400 — invalid `start` or no catch-up streams
    ///   403 — network or channel ACL denied
    ///   404 — channel not found
    ///   503 — session service unavailable
    func startCatchupSession(channelUuid: String, startISO8601: String) async throws -> CatchupSessionCreateResponse {
        guard !config.isDemoMode else { throw PVRClientError.invalidResponse }
        if useOutputEndpoints { throw PVRClientError.invalidResponse }
        guard let url = URL(string: "\(baseURL)/api/catchup/sessions/") else {
            throw PVRClientError.invalidResponse
        }
        let request = CatchupSessionRequest(channelUuid: channelUuid, startISO8601: startISO8601)
        let body = try JSONEncoder().encode(request)
        return try await authenticatedRequest(url, method: "POST", body: body)
    }

    /// Best-effort DELETE for a catch-up session. Server returns
    /// 204 on success, 404 if the session is gone or owned by
    /// another user (the existence-check hides other users'
    /// sessions — see issue #119 comment §1). The caller is
    /// expected to swallow errors; the server reaps on idle TTL.
    func endCatchupSession(_ sessionId: String) async {
        guard !config.isDemoMode else { return }
        if useOutputEndpoints { return }
        guard let url = URL(string: "\(baseURL)/api/catchup/sessions/\(sessionId)/") else {
            return
        }
        try? await authenticatedRequestNoContent(url, method: "DELETE")
    }

    // MARK: - Environment (#112)

    /// Fetches the server's environment diagnostics from
    /// `GET /api/core/settings/env/`. Returns nil when the client is
    /// running in output-only mode (HDHR / M3U / XC) since the
    /// endpoint requires the JWT-or-API-key auth path that those
    /// deployments don't expose. The local mock fixture does expose it.
    ///
    /// The endpoint is what powers the "Public IP" panel in the
    /// Dispatcharr web UI sidebar; the iOS / tvOS / macOS client
    /// surfaces the same values in Settings → Server.
    func getEnvironmentSettings() async throws -> EnvironmentSettings? {
        guard !config.isDemoMode || config.isMockServer else { return nil }
        if useOutputEndpoints { return nil }
        guard let url = URL(string: "\(baseURL)/api/core/settings/env/") else {
            throw PVRClientError.invalidResponse
        }
        return try await authenticatedRequest(url)
    }

    // MARK: - Stream Switching

    /// Streams assigned to a channel, in the channel's configured order.
    func getChannelStreams(channelId: Int) async throws -> [ChannelStream] {
        guard !config.isDemoMode else { return [] }
        if useOutputEndpoints { return [] }
        guard let url = URL(string: "\(baseURL)/api/channels/channels/\(channelId)/streams/") else {
            throw PVRClientError.invalidResponse
        }
        return try await authenticatedRequest(url)
    }

    /// Resolves a proxy channel UUID (as reported by `/proxy/ts/status`) to its
    /// Dispatcharr channel id. Uses the map built while loading channels, falling
    /// back to the `by-uuids` endpoint when the channel list hasn't been loaded yet.
    func channelId(forUUID uuid: String) async -> Int? {
        if let cached = uuidToChannelId[uuid] { return cached }
        guard !config.isDemoMode, !useOutputEndpoints else { return nil }
        guard let url = URL(string: "\(baseURL)/api/channels/channels/by-uuids/"),
              let body = try? JSONSerialization.data(withJSONObject: ["uuids": [uuid]]) else { return nil }
        guard let channels: [DispatcharrChannel] = try? await authenticatedRequest(url, method: "POST", body: body) else {
            return nil
        }
        for channel in channels {
            if let channelUUID = channel.uuid, !channelUUID.isEmpty {
                uuidToChannelId[channelUUID] = channel.id
                channelIdToUUID[channel.id] = channelUUID
            }
        }
        return uuidToChannelId[uuid]
    }

    /// Reverse of `channelId(forUUID:)` — resolves a numeric `Channel.id` (what
    /// the rest of the UI works with) to the Dispatcharr channel UUID the
    /// catch-up session API requires (#119). Populated by `getChannels()` /
    /// `getChannelSummary(profileId:)`, so callers should only rely on this
    /// after the channel list has loaded.
    func channelUUID(forChannelId id: Int) -> String? {
        channelIdToUUID[id]
    }

    /// Switches the source an active channel is streaming from (admin only).
    func switchStream(channelUUID: String, streamId: Int) async throws {
        guard !config.isDemoMode else { return }
        guard !useOutputEndpoints else {
            throw PVRClientError.apiError("Stream switching requires API access")
        }
        guard let url = URL(string: "\(baseURL)/proxy/ts/change_stream/\(channelUUID)"),
              let body = try? JSONSerialization.data(withJSONObject: ["stream_id": streamId]) else {
            throw PVRClientError.invalidResponse
        }
        _ = try await authenticatedRequestData(url, method: "POST", body: body)
    }

    // MARK: - M3U Accounts

    func getM3UAccounts() async throws -> [M3UAccount] {
        guard !config.isDemoMode else { return [] }
        if useOutputEndpoints { return [] }
        guard let url = URL(string: "\(baseURL)/api/m3u/accounts/") else {
            throw PVRClientError.invalidResponse
        }
        let items: [M3UAccount] = try await fetchAllPages(url)
        var cache: [Int: String] = [:]
        for account in items {
            for profile in account.profiles {
                cache[profile.id] = profile.name
            }
        }
        m3uProfileNameCache = cache
        return items
    }

    /// Resolves an M3U profile ID to its display name using the cache populated by `getM3UAccounts()`.
    func m3uProfileName(forId id: Int) -> String? {
        m3uProfileNameCache[id]
    }

    /// Ensures the profile-name cache is populated, fetching M3U accounts if needed.
    func ensureM3UProfileNamesLoaded() async {
        guard m3uProfileNameCache.isEmpty else { return }
        _ = try? await getM3UAccounts()
    }

    // MARK: - M3U / XC / XMLTV Parsers (Streamer endpoints)

    /// Fetch channels from the unauthenticated M3U output endpoint
    private func getChannelsFromM3U() async throws -> [Channel] {
        guard let url = URL(string: "\(baseURL)/output/m3u?tvg_id_source=channel_number") else {
            throw PVRClientError.invalidResponse
        }

        let start = CFAbsoluteTimeGetCurrent()
        let (data, response) = try await loggedData(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw PVRClientError.invalidResponse
        }

        guard let content = String(data: data, encoding: .utf8) else {
            throw PVRClientError.invalidResponse
        }

        let lines = content.components(separatedBy: .newlines)
        var channels: [Channel] = []
        channelLogoURLs = [:]
        channelIdToUUID = [:]
        var groupSet: [String: Int] = [:] // group-title → generated ID
        var nextGroupId = 1

        let extinfPattern = try NSRegularExpression(pattern: #"#EXTINF:[^,]*,(.*)"#)
        let attrPattern = try NSRegularExpression(pattern: #"(\w[\w-]*)="([^"]*)""#)

        var i = 0
        while i < lines.count {
            let line = lines[i]
            i += 1

            guard line.hasPrefix("#EXTINF:") else { continue }

            // Extract attributes
            let fullRange = NSRange(line.startIndex..., in: line)
            var attrs: [String: String] = [:]
            var channelName = ""

            if let nameMatch = extinfPattern.firstMatch(in: line, range: fullRange),
               let nameRange = Range(nameMatch.range(at: 1), in: line) {
                channelName = String(line[nameRange])
            }

            for match in attrPattern.matches(in: line, range: fullRange) {
                if let keyRange = Range(match.range(at: 1), in: line),
                   let valRange = Range(match.range(at: 2), in: line) {
                    attrs[String(line[keyRange])] = String(line[valRange])
                }
            }

            // Find stream URL (next non-# non-empty line)
            var streamURL: String?
            while i < lines.count {
                let nextLine = lines[i].trimmingCharacters(in: .whitespaces)
                i += 1
                if nextLine.isEmpty || nextLine.hasPrefix("#") { continue }
                streamURL = nextLine
                break
            }

            let tvgId = attrs["tvg-id"]
            let tvgName = attrs["tvg-name"] ?? channelName
            let tvgLogo = attrs["tvg-logo"]
            let tvgChno = attrs["tvg-chno"].flatMap { Int($0) }
            let groupTitle = attrs["group-title"]

            let chno = tvgChno ?? (Int(tvgId ?? "") ?? channels.count + 1)

            // Resolve group ID
            var groupId: Int?
            if let groupTitle, !groupTitle.isEmpty {
                if let existing = groupSet[groupTitle] {
                    groupId = existing
                } else {
                    groupId = nextGroupId
                    groupSet[groupTitle] = nextGroupId
                    nextGroupId += 1
                }
            }

            // Extract UUID from proxy stream URL if available
            if let streamURL, let uuidRange = streamURL.range(of: "/proxy/ts/stream/") {
                let uuid = String(streamURL[uuidRange.upperBound...])
                channelIdToUUID[chno] = uuid
            }

            if let tvgLogo, !tvgLogo.isEmpty {
                channelLogoURLs[chno] = tvgLogo
            }

            channels.append(Channel(
                id: chno,
                name: tvgName,
                number: chno,
                hasIcon: tvgLogo != nil && !tvgLogo!.isEmpty,
                streamURL: streamURL,
                groupId: groupId,
                logoURL: tvgLogo
            ))
        }

        // Build channel groups
        outputChannelGroups = groupSet.map { ChannelGroup(id: $0.value, name: $0.key) }
            .sorted { $0.id < $1.id }

        print("[Dispatcharr] Parsed \(channels.count) channels from M3U in \(String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - start) * 1000))ms")
        return channels
    }

    /// Fetch channels from the XC live streams API
    private func getChannelsFromXC() async throws -> [Channel] {
        let encodedUser = config.username.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? config.username
        let encodedPass = config.password.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? config.password

        guard let url = URL(string: "\(baseURL)/player_api.php?username=\(encodedUser)&password=\(encodedPass)&action=get_live_streams") else {
            throw PVRClientError.invalidResponse
        }

        let start = CFAbsoluteTimeGetCurrent()
        let (data, response) = try await loggedData(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw PVRClientError.invalidResponse
        }

        let streams = try JSONDecoder().decode([XCLiveStream].self, from: data)

        channelLogoURLs = [:]
        var channels: [Channel] = []

        for stream in streams {
            if let icon = stream.streamIcon, !icon.isEmpty {
                channelLogoURLs[stream.streamId] = icon
            }

            let groupId = stream.categoryId.flatMap { Int($0) }

            channels.append(Channel(
                id: stream.streamId,
                name: stream.name,
                number: stream.num,
                hasIcon: stream.streamIcon != nil && !stream.streamIcon!.isEmpty,
                streamURL: nil,
                groupId: groupId,
                logoURL: stream.streamIcon
            ))
        }

        // Fetch categories for group names
        if let catURL = URL(string: "\(baseURL)/player_api.php?username=\(encodedUser)&password=\(encodedPass)&action=get_live_categories") {
            do {
                let (catData, catResponse) = try await loggedData(from: catURL)
                if let httpCatResponse = catResponse as? HTTPURLResponse,
                   (200...299).contains(httpCatResponse.statusCode) {
                    let categories = try JSONDecoder().decode([XCCategory].self, from: catData)
                    outputChannelGroups = categories.compactMap { cat in
                        guard let id = Int(cat.categoryId) else { return nil }
                        return ChannelGroup(id: id, name: cat.categoryName)
                    }
                }
            } catch {
                // Non-fatal: groups just won't have names
                outputChannelGroups = []
            }
        }

        print("[Dispatcharr] Parsed \(channels.count) channels from XC API in \(String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - start) * 1000))ms")
        return channels
    }

    /// Fetch EPG data from the XMLTV output endpoint
    private func getAllListingsFromEPG(channels: [Channel]) async throws -> [Int: [Program]] {
        guard let url = URL(string: "\(baseURL)/output/epg?tvg_id_source=channel_number") else {
            throw PVRClientError.invalidResponse
        }

        let start = CFAbsoluteTimeGetCurrent()
        let (data, response) = try await loggedData(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw PVRClientError.invalidResponse
        }

        // Build channel number lookup from the channels array
        let channelNumberToId: [String: Int] = Dictionary(
            channels.map { (String($0.number), $0.id) },
            uniquingKeysWith: { first, _ in first }
        )

        // Parsing is CPU-heavy (multi-MB XML, hundreds of thousands of allocations).
        // Run on a background executor so the main actor stays responsive.
        let programs = await Task.detached(priority: .userInitiated) { () -> [Int: [Program]] in
            let delegate = XMLTVParserDelegate(channelNumberToId: channelNumberToId)
            let parser = XMLParser(data: data)
            parser.delegate = delegate
            parser.parse()
            return delegate.programs
        }.value

        print("[Dispatcharr] Parsed \(programs.values.reduce(0) { $0 + $1.count }) programs from XMLTV in \(String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - start) * 1000))ms")
        return programs
    }
}

// MARK: - XMLTV Parser

nonisolated final class XMLTVParserDelegate: NSObject, XMLParserDelegate {
    var programs: [Int: [Program]] = [:]
    private let channelNumberToId: [String: Int]

    private var currentElement: Field = .none
    private var currentChannelAttr = ""
    private var currentStartAttr = ""
    private var currentStopAttr = ""
    // Use buffer arrays + joined() to avoid O(n²) String += chunks for long descs.
    private var titleBuf: [String] = []
    private var subTitleBuf: [String] = []
    private var descBuf: [String] = []
    private var categoryBuf: [String] = []
    private var episodeNumBuf: [String] = []
    private var currentEpisodeNumSystem = ""
    private var parsedSeason: Int?
    private var parsedEpisode: Int?
    private var isNew = false
    private var isLive = false
    private var inProgramme = false

    private enum Field { case none, title, subTitle, desc, category, episodeNum, other }

    init(channelNumberToId: [String: Int]) {
        self.channelNumberToId = channelNumberToId
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "title": currentElement = .title
        case "sub-title": currentElement = .subTitle
        case "desc": currentElement = .desc
        case "category": currentElement = .category
        case "episode-num":
            currentElement = .episodeNum
            currentEpisodeNumSystem = attributeDict["system"] ?? ""
            episodeNumBuf.removeAll(keepingCapacity: true)
        case "new", "live":
            currentElement = .other
            if elementName == "new" { isNew = true } else { isLive = true }
        case "programme":
            isNew = false
            isLive = false
            currentElement = .other
            inProgramme = true
            currentChannelAttr = attributeDict["channel"] ?? ""
            currentStartAttr = attributeDict["start"] ?? ""
            currentStopAttr = attributeDict["stop"] ?? ""
            titleBuf.removeAll(keepingCapacity: true)
            subTitleBuf.removeAll(keepingCapacity: true)
            descBuf.removeAll(keepingCapacity: true)
            categoryBuf.removeAll(keepingCapacity: true)
            parsedSeason = nil
            parsedEpisode = nil
        default:
            currentElement = .other
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inProgramme else { return }
        switch currentElement {
        case .title: titleBuf.append(string)
        case .subTitle: subTitleBuf.append(string)
        case .desc: descBuf.append(string)
        case .category: categoryBuf.append(string)
        case .episodeNum: episodeNumBuf.append(string)
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "episode-num" && inProgramme {
            let num = episodeNumBuf.joined().trimmingCharacters(in: .whitespacesAndNewlines)
            if currentEpisodeNumSystem == "xmltv_ns" {
                let parts = num.split(separator: ".")
                if parts.count >= 2,
                   let s = Int(parts[0]), let e = Int(parts[1]) {
                    parsedSeason = s + 1
                    parsedEpisode = e + 1
                }
            } else if currentEpisodeNumSystem == "onscreen" {
                if let info = SeriesInfo.parse(name: num) {
                    parsedSeason = info.season
                    parsedEpisode = info.episode
                }
            }
            currentElement = .other
            return
        }

        if elementName == "programme" {
            inProgramme = false

            guard let channelId = channelNumberToId[currentChannelAttr],
                  let startEpoch = Self.parseXMLTVDate(currentStartAttr),
                  let stopEpoch = Self.parseXMLTVDate(currentStopAttr),
                  stopEpoch > startEpoch else {
                return
            }

            // Hash directly without intermediate string allocation.
            var hasher = Hasher()
            hasher.combine(currentChannelAttr)
            hasher.combine(currentStartAttr)
            let programId = abs(hasher.finalize())

            let category = categoryBuf.joined()
            let genres: [String]? = category.isEmpty ? nil : [category]
            let title = titleBuf.joined()
            let subTitle = subTitleBuf.joined()
            let desc = descBuf.joined()

            let program = Program(
                id: programId,
                name: title,
                subtitle: subTitle.isEmpty ? nil : subTitle,
                desc: desc.isEmpty ? nil : desc,
                start: startEpoch,
                end: stopEpoch,
                genres: genres,
                channelId: channelId,
                season: parsedSeason,
                episode: parsedEpisode,
                flaggedNew: isNew,
                flaggedLive: isLive
            )

            programs[channelId, default: []].append(program)
        }

        if elementName != "programme" && elementName != "episode-num" {
            currentElement = .other
        }
    }

    /// Parse "yyyyMMddHHmmss ±ZZZZ" or "yyyyMMddHHmmss" → unix epoch seconds.
    /// ~10–30× faster than DateFormatter for hundreds of thousands of programs.
    private static func parseXMLTVDate(_ s: String) -> Int? {
        let bytes = Array(s.utf8)
        guard bytes.count >= 14 else { return nil }
        @inline(__always) func d(_ i: Int) -> Int { Int(bytes[i]) - 48 }
        @inline(__always) func two(_ i: Int) -> Int? {
            let a = d(i), b = d(i + 1)
            guard (0...9).contains(a), (0...9).contains(b) else { return nil }
            return a * 10 + b
        }
        let y = d(0) * 1000 + d(1) * 100 + d(2) * 10 + d(3)
        guard (0...9999).contains(y) else { return nil }
        guard let mo = two(4), let da = two(6),
              let h = two(8), let mi = two(10), let se = two(12) else { return nil }

        // Days from civil (Howard Hinnant)
        let yy = mo <= 2 ? y - 1 : y
        let era = (yy >= 0 ? yy : yy - 399) / 400
        let yoe = yy - era * 400
        let mp = mo + (mo > 2 ? -3 : 9)
        let doy = (153 * mp + 2) / 5 + da - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146097 + doe - 719468
        var epoch = days * 86400 + h * 3600 + mi * 60 + se

        // Optional " ±HHMM" timezone offset.
        if bytes.count >= 20, bytes[14] == 0x20 {
            let sign = bytes[15]
            if sign == 0x2B || sign == 0x2D {
                if let oh = two(16), let om = two(18) {
                    let offset = oh * 3600 + om * 60
                    epoch -= sign == 0x2B ? offset : -offset
                }
            }
        }
        return epoch
    }
}

// MARK: - XC API Models

private nonisolated struct XCLiveStream: Decodable {
    let num: Int
    let name: String
    let streamId: Int
    let streamIcon: String?
    let categoryId: String?

    enum CodingKeys: String, CodingKey {
        case num, name
        case streamId = "stream_id"
        case streamIcon = "stream_icon"
        case categoryId = "category_id"
    }
}

private nonisolated struct XCCategory: Decodable {
    let categoryId: String
    let categoryName: String

    enum CodingKeys: String, CodingKey {
        case categoryId = "category_id"
        case categoryName = "category_name"
    }
}

// MARK: - API Response Models

private nonisolated struct TokenResponse: Decodable {
    let access: String
    let refresh: String
}

private nonisolated struct TokenRefreshResponse: Decodable {
    let access: String
    let refresh: String?
}

private nonisolated struct DispatcharrAPIErrorResponse: Decodable {
    let detail: String?
    let message: String?
    let error: String?
    let nonFieldErrors: [String]?
    let errors: [String: [String]]?

    enum CodingKeys: String, CodingKey {
        case detail, message, error, errors
        case nonFieldErrors = "non_field_errors"
    }

    var bestMessage: String? {
        if let detail, !detail.isEmpty { return detail }
        if let message, !message.isEmpty { return message }
        if let error, !error.isEmpty { return error }
        if let first = nonFieldErrors?.first, !first.isEmpty { return first }
        if let firstError = errors?.values.first?.first, !firstError.isEmpty { return firstError }
        return nil
    }
}

private nonisolated struct EPGGridResponse: Decodable, Sendable {
    let data: [DispatcharrProgram]
}

private nonisolated struct DispatcharrEPGData: Decodable, Sendable {
    let id: Int
    let tvgId: String?

    enum CodingKeys: String, CodingKey {
        case id
        case tvgId = "tvg_id"
    }
}

// Dispatcharr API models extracted to individual files:
// DispatcharrProgram.swift, DispatcharrRecording.swift, DispatcharrCustomProperties.swift,
// DispatcharrProgramRef.swift, M3UAccount.swift, ProxyStatusResponse.swift,
// DispatcharrChannel.swift, DispatcharrListResponse.swift, DispatcharrCodingHelpers.swift



// MARK: - Recording Request Model

private nonisolated struct DispatcharrRecordingRequest: Encodable {
    let startTime: String
    let endTime: String
    let channel: Int
    let customProperties: DispatcharrCustomProperties

    enum CodingKeys: String, CodingKey {
        case startTime = "start_time"
        case endTime = "end_time"
        case channel
        case customProperties = "custom_properties"
    }
}

private nonisolated struct DispatcharrSeriesRuleRequest: Encodable {
    let mode: String
    let title: String
    let tvgId: String

    enum CodingKeys: String, CodingKey {
        case mode
        case title
        case tvgId = "tvg_id"
    }
}

private nonisolated struct DispatcharrSeriesRulesResponse: Decodable {
    let success: Bool?
    let rules: [DispatcharrSeriesRuleResponseItem]?
}

private nonisolated struct DispatcharrSeriesRuleResponseItem: Decodable {
    let mode: String?
    let title: String?
    let tvgId: String?

    enum CodingKeys: String, CodingKey {
        case mode
        case title
        case tvgId = "tvg_id"
    }
}

private nonisolated struct DispatcharrSeriesRulesEvaluateRequest: Encodable {
    let tvgId: String

    enum CodingKeys: String, CodingKey {
        case tvgId = "tvg_id"
    }
}

private nonisolated struct DispatcharrSeriesRulesEvaluateResponse: Decodable {
    let success: Bool?
    let scheduled: Int?
    let details: [DispatcharrSeriesRulesEvaluateDetail]?
}

private nonisolated struct DispatcharrSeriesRulesEvaluateDetail: Decodable {
    let tvgId: String?
    let title: String?
    let status: String?
    let created: Int?

    enum CodingKeys: String, CodingKey {
        case tvgId = "tvg_id"
        case title
        case status
        case created
    }
}
