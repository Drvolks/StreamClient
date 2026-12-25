//
//  DispatcherClient+Authentication.swift
//  DispatcherPVR
//
//  Signing in with an API key, a JWT pair or Xtream Codes credentials
//

import Foundation

extension DispatcherClient {
    private static let apiKeyPath = "/dispatcharr/api-key"
    private static let jwtPath = "/dispatcharr/jwt"
    private static let xcPath = "/dispatcharr/xc"

    func authenticate() async throws {
        guard !config.isDemoMode else { isAuthenticated = true; return }
        guard config.isConfigured else { throw PVRClientError.notConfigured }

        // Coalesce concurrent auth calls — only one in-flight at a time
        if let existing = authInProgress {
            return try await existing.value
        }

        if let remaining = signInNotBefore?.timeIntervalSinceNow, remaining > 0 {
            logAuth(Self.jwtPath, "Sign-in skipped: server rate limit, retry in \(Int(remaining.rounded(.up)))s", success: false)
            throw PVRClientError.rateLimited(retryAfter: remaining)
        }
        signInNotBefore = nil

        let task = Task {
            if config.apiKey.isEmpty {
                try await signingIn("JWT", path: Self.jwtPath, signInWithPassword)
            } else {
                try await signingIn("API key", path: Self.apiKeyPath, signInWithAPIKey)
            }
        }
        authInProgress = task
        defer { authInProgress = nil }
        try await task.value
    }

    private func logAuth(_ path: String, _ detail: String, status: Int? = nil, success: Bool = true, size: Int = 0) {
        connection.log("AUTH", path, detail, status: status, success: success, size: size)
    }

    /// Runs a sign-in, logging how it starts and fails.
    private func signingIn(_ name: String, path: String, _ signIn: () async throws -> Void) async throws {
        isConnecting = true
        defer { isConnecting = false }
        logAuth(path, "Starting Dispatcharr \(name) authentication against \(baseURL)")
        connection.log("INFO", path, "Using server URL \(baseURL)")
        do {
            try await signIn()
        } catch let error as PVRClientError {
            logAuth(path, "\(name) authentication error: \(error.localizedDescription)", success: false)
            throw error
        } catch {
            logAuth(path, "\(name) authentication threw unexpected error: \(error.localizedDescription)", success: false)
            throw PVRClientError.networkError(error)
        }
    }

    /// Logs why a sign-in was refused and returns the error to throw.
    private func refusal(
        _ path: String, _ detail: String, status: Int? = nil, size: Int = 0, _ error: PVRClientError = .invalidResponse
    ) -> PVRClientError {
        logAuth(path, detail, status: status, success: false, size: size)
        return error
    }

    /// API key auth: use X-API-Key header, no JWT flow needed
    private func signInWithAPIKey() async throws {
        // Accessible to all authenticated users regardless of role
        guard let url = connection.url("/api/accounts/users/me/") else {
            throw refusal(Self.apiKeyPath, "Invalid URL for API key probe")
        }
        var request = URLRequest(url: url)
        request.setValue(config.apiKey, forHTTPHeaderField: "X-API-Key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (_, response) = try await connection.data(for: request, connecting: true)
        guard let status = response.httpStatus else {
            throw refusal(Self.apiKeyPath, "API key probe returned a non-HTTP response")
        }
        if status == 401 || status == 403 {
            throw refusal(Self.apiKeyPath, "API key rejected", status: status, .authenticationFailed)
        }
        guard status.isHTTPSuccess else {
            throw refusal(Self.apiKeyPath, "Unexpected API key auth status", status: status)
        }
        accessToken = config.apiKey
        refreshToken = nil
        useApiKeyAuth = true
        isAuthenticated = true
        logAuth(Self.apiKeyPath, "API key authentication succeeded", status: status)
    }

    private func signInWithPassword() async throws {
        if await resumeSavedSession() { return }

        guard let request = try tokenRequest("/api/accounts/token/", body: [
            "username": config.username, "password": config.password
        ]) else {
            throw refusal(Self.jwtPath, "Invalid URL for token endpoint")
        }
        let (data, response) = try await connection.data(for: request, connecting: true, retriesRateLimit: false)

        switch response.httpStatus {
        case nil:
            throw refusal(Self.jwtPath, "Token endpoint returned a non-HTTP response", size: data.count)
        case 200:
            break
        case 400, 401:
            // JWT failed — try XC API as fallback (password may be XC, not Django)
            let error = refusal(Self.jwtPath, "JWT auth rejected, trying XC fallback",
                                status: response.httpStatus, size: data.count, .authenticationFailed)
            if try await authenticateViaXC() { return }
            throw error
        case 429:
            let delay = RetryAfter.delay(from: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After"))
            signInNotBefore = Date().addingTimeInterval(delay)
            throw refusal(Self.jwtPath, "Server is limiting sign-ins; next attempt in \(Int(delay))s",
                          status: 429, size: data.count, .rateLimited(retryAfter: delay))
        case let status:
            throw refusal(Self.jwtPath, "Unexpected token endpoint status", status: status, size: data.count)
        }

        let tokens = try JSONDecoder().decode(DispatcharrTokenPair.self, from: data)
        accessToken = tokens.access
        refreshToken = tokens.refresh
        DispatcharrSessionStore.save(access: tokens.access, refresh: tokens.refresh, for: config)
        useApiKeyAuth = false
        isAuthenticated = true
        logAuth(Self.jwtPath, "JWT authentication succeeded", status: 200, size: data.count)
    }

    /// Try authenticating via XC API (for streamer users with XC credentials)
    private func authenticateViaXC() async throws -> Bool {
        guard !config.username.isEmpty, !config.password.isEmpty, let url = xcURL() else { return false }
        logAuth(Self.xcPath, "Attempting XC fallback authentication")

        let (_, response) = try await connection.data(from: url, connecting: true)
        guard response.isHTTPSuccess else {
            logAuth(Self.xcPath, "XC fallback authentication failed", status: response.httpStatus, success: false)
            return false
        }

        // XC auth succeeded — mark as authenticated without JWT tokens
        useApiKeyAuth = false
        useOutputEndpoints = true
        isAuthenticated = true
        logAuth(Self.xcPath, "XC fallback authentication succeeded", status: response.httpStatus)
        return true
    }

    /// The Xtream Codes API address, credentials included.
    func xcURL(action: String? = nil) -> URL? {
        connection.url(
            "/player_api.php?username=\(config.username.urlEncoded())&password=\(config.password.urlEncoded())"
                + (action.map { "&action=\($0)" } ?? "")
        )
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
        logAuth(Self.jwtPath, "Resumed the saved session; no sign-in needed")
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

    func fetchUserLevel() async throws -> Int {
        guard !config.isDemoMode else { return 10 }
        // XC-only users have no JWT/API key — they are always streamers (level 0)
        if useOutputEndpoints && accessToken == nil { return 0 }
        let user: DispatcharrUser = try await authenticatedRequest(connection.url("/api/accounts/users/me/"))
        return user.userLevel
    }

    // MARK: - Token Refresh

    /// Renews a JWT access token 5 minutes before it expires. During a long
    /// recording mpv fetches every chunk with the token while the app may
    /// send no request of its own, so waiting for a 401 to renew would let
    /// the stream fail first. API keys don't expire and have no `exp`.
    func scheduleTokenRenewal() {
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

    private func tokenRequest(_ path: String, body: [String: String]) throws -> URLRequest? {
        guard let url = connection.url(path) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private func refreshAccessToken() async throws {
        guard let refreshToken else {
            DispatcharrSessionStore.clear()
            throw PVRClientError.sessionExpired
        }
        guard let request = try tokenRequest("/api/accounts/token/refresh/", body: ["refresh": refreshToken]) else {
            throw PVRClientError.invalidResponse
        }
        let (data, response) = try await connection.data(for: request, retriesRateLimit: false)
        guard response.httpStatus == 200 else {
            // Refresh failed, need full re-auth
            self.refreshToken = nil
            DispatcharrSessionStore.clear()
            throw PVRClientError.sessionExpired
        }

        let tokens = try JSONDecoder().decode(DispatcharrTokenPair.self, from: data)
        accessToken = tokens.access
        // Servers that rotate refresh tokens send a new one.
        if let rotated = tokens.refresh {
            self.refreshToken = rotated
        }
        DispatcharrSessionStore.save(access: tokens.access, refresh: self.refreshToken, for: config)
    }

    /// After a 401: renews the token when there is one to renew, otherwise
    /// drops the session so the next request signs in again.
    func renewRejectedSession() async {
        if !useApiKeyAuth {
            if (try? await refreshAccessToken()) != nil { return }
            // Drop the saved session first, or sign-in would resume the rejected token.
            DispatcharrSessionStore.clear()
        }
        isAuthenticated = false
    }
}
