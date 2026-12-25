//
//  PVRConnection.swift
//  PVR Client
//
//  What both PVR clients share: the server configuration, the address in use
//  on the current network, and requests that retry transient failures and
//  leave a trace in the Event Log.
//

import Foundation

@MainActor
final class PVRConnection {
    var config: ServerConfig
    let networkPath: any NetworkPathReporting
    let session = makeSession(waitsForConnectivity: true, requestTimeout: 30, resourceTimeout: 300)
    /// Session for user-initiated connect attempts. Unlike `session` it never
    /// waits for connectivity, so an unreachable or unresolvable host surfaces a
    /// real error in seconds instead of parking the Save spinner for minutes.
    private let connectSession = makeSession(waitsForConnectivity: false, requestTimeout: 15, resourceTimeout: 30)
    private let eventLogger: any NetworkEventLogging

    init(config: ServerConfig?, eventLogger: any NetworkEventLogging, networkPath: any NetworkPathReporting) {
        self.config = config ?? ServerConfig.load()
        self.eventLogger = eventLogger
        self.networkPath = networkPath
    }

    private static func makeSession(
        waitsForConnectivity: Bool, requestTimeout: TimeInterval, resourceTimeout: TimeInterval
    ) -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = waitsForConnectivity
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.timeoutIntervalForResource = resourceTimeout
        return URLSession(configuration: configuration)
    }

    // MARK: - Addresses

    /// Base URL for every request and playback URL. Resolved per call, so a
    /// network change applies to the next request or stream (#165).
    var baseURL: String {
        config.activeBaseURL(
            onExpensiveNetwork: networkPath.isExpensive,
            currentWiFiSSID: config.customHostMode == .outsideWiFiNetwork ? networkPath.currentWiFiSSID : nil
        )
    }

    /// `path` on the server, with `query` percent-encoded.
    func url(_ path: String, query: [(name: String, value: String)] = []) -> URL? {
        guard !query.isEmpty else { return URL(string: baseURL + path) }
        var components = URLComponents(string: baseURL + path)
        components?.queryItems = query.map { URLQueryItem(name: $0.name, value: $0.value) }
        return components?.url
    }

    // MARK: - Event Log

    /// Logs an event tagged with the host it went to: the request URL's when
    /// known, otherwise the active base URL, which differs from the server
    /// address while the custom host is in use (#165).
    func log(
        _ method: String, _ path: String, _ detail: String?,
        status: Int? = nil, success: Bool = true, durationMs: Int = 0, size: Int = 0, url: URL? = nil
    ) {
        eventLogger.log(NetworkEvent(
            timestamp: Date(), method: method, path: path, statusCode: status, isSuccess: success,
            durationMs: durationMs, responseSize: size, errorDetail: detail,
            host: NetworkEvent.hostLabel(for: url) ?? NetworkEvent.hostLabel(for: URL(string: baseURL))
        ))
    }

    /// The path and query of `url`, with credentials masked.
    static func sanitizedPath(_ url: URL?) -> String {
        guard let url else { return "?" }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let sensitiveKeys: Set<String> = ["username", "password", "api_key", "token"]
        let maskedItems = components?.queryItems?.map {
            sensitiveKeys.contains($0.name.lowercased()) ? URLQueryItem(name: $0.name, value: "***") : $0
        }
        components?.queryItems = maskedItems
        let path = components?.path ?? url.path
        guard let query = components?.query?.nonEmpty else { return path }
        return "\(path)?\(query)"
    }

    // MARK: - Requests

    /// - Parameters:
    ///   - connecting: true for a connect attempt the user is waiting for.
    ///   - retriesRateLimit: false for sign-in requests: retrying a 429 there
    ///     only extends the server's sign-in limit.
    ///   - expectedStatusCodes: non-2xx answers the caller asked for, so they
    ///     aren't logged as failures.
    func data(
        for request: URLRequest,
        connecting: Bool = false,
        retriesRateLimit: Bool = true,
        expectedStatusCodes: Set<Int> = []
    ) async throws -> (Data, URLResponse) {
        let method = request.httpMethod ?? "GET"
        let path = Self.sanitizedPath(request.url)
        let maxAttempts = NetworkRetryPolicy.maxAttempts
        var attempt = 1

        while true {
            let start = CFAbsoluteTimeGetCurrent()
            log(method, path, "Request started (attempt \(attempt)/\(maxAttempts))", url: request.url)
            do {
                let (data, response) = try await (connecting ? connectSession : session).data(for: request)
                let status = response.httpStatus
                let ok = status.map { (200...399).contains($0) || expectedStatusCodes.contains($0) } ?? false
                let willRetry = attempt < maxAttempts && status.map {
                    NetworkRetryPolicy.httpStatusCodes.contains($0) && (retriesRateLimit || $0 != 429)
                } ?? false
                let detail = willRetry
                    ? "Transient HTTP \(status ?? -1), retrying \(attempt)/\(maxAttempts)"
                    : ok ? nil : String(data: Data(data.prefix(1024)), encoding: .utf8)
                log(method, path, detail, status: status, success: ok && !willRetry,
                    durationMs: milliseconds(since: start), size: data.count, url: request.url)
                guard willRetry else { return (data, response) }
            } catch {
                let willRetry = NetworkRetryPolicy.isTransient(error) {
                    log("RETRY", "/retryability/ns-error", $0, success: false)
                } && attempt < maxAttempts
                log(method, path, NetworkRetryPolicy.describe(error, attempt: attempt, willRetry: willRetry),
                    success: false, durationMs: milliseconds(since: start), url: request.url)
                guard willRetry else { throw error }
            }
            try? await Task.sleep(for: NetworkRetryPolicy.delay(afterAttempt: attempt))
            attempt += 1
        }
    }

    func data(from url: URL, connecting: Bool = false) async throws -> (Data, URLResponse) {
        try await data(for: URLRequest(url: url), connecting: connecting)
    }
}
