//
//  TopShelfSession.swift
//  PVR Client
//
//  Read-only access to the server for the Top Shelf extension, which runs
//  without the app's clients
//

import Foundation

nonisolated struct TopShelfSession: Sendable {
    private let urlSession: URLSession
    private let baseURL: String
    /// NextPVR session id, or Dispatcharr access token.
    private let credential: String

    /// Signs in and runs `fetch`. Nothing to show is the answer to any failure.
    static func items<Item: Sendable>(
        from config: ServerConfig,
        timeout: TimeInterval,
        waitsForConnectivity: Bool = false,
        fetch: (TopShelfSession) async throws -> [Item]
    ) async -> [Item] {
        guard config.isConfigured, !config.isDemoMode else { return [] }
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = waitsForConnectivity
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        let urlSession = URLSession(configuration: configuration)
        defer { urlSession.invalidateAndCancel() }
        do {
            return try await fetch(TopShelfSession(config: config, urlSession: urlSession))
        } catch {
            return []
        }
    }

    private func get<T: Decodable>(_ path: String, query: [String: String], bearer: String? = nil) async throws -> T {
        var components = URLComponents(string: baseURL + path)
        if !query.isEmpty { components?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await urlSession.data(for: request)
        guard response.isHTTPSuccess else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    #if DISPATCHERPVR
    /// Uses the session shared with the app; signs in only when it has to.
    private init(config: ServerConfig, urlSession: URLSession) async throws {
        self.urlSession = urlSession
        baseURL = config.activeBaseURL(onExpensiveNetwork: false)
        credential = try await DispatcharrSessionStore.accessToken(config: config, session: urlSession)
    }

    func get<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        try await get(path, query: query, bearer: credential)
    }

    func list<T: Decodable & Sendable>(_ path: String, query: [String: String] = [:]) async throws -> [T] {
        let response: DispatcharrListResponse<T> = try await get(path, query: query)
        return response.allItems
    }
    #else
    private init(config: ServerConfig, urlSession: URLSession) async throws {
        let baseURL = config.activeBaseURL(onExpensiveNetwork: false)
        let guest = TopShelfSession(urlSession: urlSession, baseURL: baseURL, credential: "")
        let initiated: SessionInitiateResponse = try await guest.call(
            "session.initiate", ["ver": "1.0", "device": "TopShelf", "sid": nil]
        )
        guard let sid = initiated.sid, let salt = initiated.salt else { throw URLError(.userAuthenticationRequired) }
        self.init(urlSession: urlSession, baseURL: baseURL, credential: sid)
        let login: SessionLoginResponse = try await call(
            "session.login", ["md5": MD5Hasher.hash(":\(MD5Hasher.hash(config.pin)):\(salt)")]
        )
        guard login.isSuccess else { throw URLError(.userAuthenticationRequired) }
    }

    private init(urlSession: URLSession, baseURL: String, credential: String) {
        self.urlSession = urlSession
        self.baseURL = baseURL
        self.credential = credential
    }

    /// Calls a NextPVR method; a nil parameter is left out.
    func call<T: Decodable>(_ method: String, _ parameters: [String: String?] = [:]) async throws -> T {
        let query: [String: String?] = ["method": method, "sid": credential, "format": "json"]
        return try await get("/services/service", query: query.merging(parameters) { $1 }.compactMapValues { $0 })
    }
    #endif
}
