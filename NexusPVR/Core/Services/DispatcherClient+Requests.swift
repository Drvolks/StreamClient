//
//  DispatcherClient+Requests.swift
//  DispatcherPVR
//
//  Authenticated requests to the REST API
//

import Foundation

extension DispatcherClient {
    func streamAuthHeaders() -> [String: String] {
        guard let token = accessToken else { return [:] }
        return useApiKeyAuth ? ["X-API-Key": token] : ["Authorization": "Bearer \(token)"]
    }

    /// A nil `url` is one that couldn't be built; it fails like a bad answer.
    func authenticatedRequest<T: Decodable>(_ url: URL?, method: String = "GET", body: Data? = nil) async throws -> T {
        let data = try await authenticatedRequestData(url, method: method, body: body)
        do {
            return try await Self.decodeOffMainActor(data)
        } catch is DecodingError {
            throw PVRClientError.invalidResponse
        }
    }

    @discardableResult
    func authenticatedRequestData(_ url: URL?, method: String = "GET", body: Data? = nil) async throws -> Data {
        let (data, response) = try await authenticatedResponse(url, method: method, body: body)
        let status = response.statusCode
        guard status.isHTTPSuccess else {
            let message = (try? JSONDecoder().decode(DispatcharrAPIErrorResponse.self, from: data))?.bestMessage
                ?? String(data: Data(data.prefix(512)), encoding: .utf8)?.nonEmpty
                ?? "Request failed with status \(status)"
            connection.log(method, PVRConnection.sanitizedPath(url), message,
                           status: status, success: false, size: data.count, url: url)
            throw PVRClientError.apiError("HTTP \(status): \(message)")
        }
        return data
    }

    func authenticatedDelete(_ url: URL?) async throws {
        let (_, response) = try await authenticatedResponse(url, method: "DELETE")
        guard response.statusCode.isHTTPSuccess else {
            throw PVRClientError.apiError("Request failed with status \(response.statusCode)")
        }
    }

    /// Sends an authenticated request and returns the response whatever its
    /// status, after the 401 refresh/re-auth dance. `expectedStatusCodes` are
    /// non-2xx answers the caller asked for, so they aren't logged as failures.
    func authenticatedResponse(
        _ url: URL?,
        method: String = "GET",
        body: Data? = nil,
        expectedStatusCodes: Set<Int> = []
    ) async throws -> (Data, HTTPURLResponse) {
        guard let url else { throw PVRClientError.invalidResponse }
        if !isAuthenticated {
            try await authenticate()
        }
        guard accessToken != nil else { throw PVRClientError.sessionExpired }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.allHTTPHeaderFields = streamAuthHeaders()
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }

        do {
            let (data, response) = try await connection.data(for: request, expectedStatusCodes: expectedStatusCodes)
            guard let response = response as? HTTPURLResponse else { throw PVRClientError.invalidResponse }
            guard response.statusCode == 401 else { return (data, response) }
        } catch let error as PVRClientError {
            throw error
        } catch {
            throw PVRClientError.networkError(error)
        }
        await renewRejectedSession()
        return try await authenticatedResponse(url, method: method, body: body, expectedStatusCodes: expectedStatusCodes)
    }

    /// Decode JSON off the main actor to avoid blocking the UI
    nonisolated static func decodeOffMainActor<T: Decodable>(_ data: Data) async throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }

    /// Fetch all items from a paginated Dispatcharr endpoint
    /// - Parameter maxPages: Maximum number of pages to fetch (0 = unlimited). Prevents unbounded memory usage for large datasets.
    func fetchAllPages<T: Decodable & Sendable>(_ url: URL?, maxPages: Int = 0) async throws -> [T] {
        // Fetch page 1 to get total count and page size
        let firstResponse: DispatcharrListResponse<T> = try await authenticatedRequest(url)
        let firstItems = firstResponse.allItems
        let pageSize = firstItems.count
        guard let url, pageSize > 0, let totalCount = firstResponse.count, totalCount > pageSize else { return firstItems }

        let totalPages = (totalCount + pageSize - 1) / pageSize
        let pagesToFetch = maxPages > 0 ? min(totalPages, maxPages) : totalPages
        guard pagesToFetch > 1 else { return firstItems }

        // Fetch remaining pages concurrently
        return try await withThrowingTaskGroup(of: (Int, [T]).self) { group in
            for page in 2...pagesToFetch {
                var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                let otherItems = (components?.queryItems ?? []).filter { $0.name != "page" }
                components?.queryItems = otherItems + [URLQueryItem(name: "page", value: String(page))]
                let pageURL = components?.url
                group.addTask {
                    let response: DispatcharrListResponse<T> = try await self.authenticatedRequest(pageURL)
                    return (page, response.allItems)
                }
            }
            var pages = [(1, firstItems)]
            for try await page in group { pages.append(page) }
            return pages.sorted { $0.0 < $1.0 }.flatMap(\.1)
        }
    }

    func absoluteURL(from pathOrURL: String) -> URL? {
        if let url = URL(string: pathOrURL), url.scheme != nil {
            return config.routedServerURL(url, activeBaseURL: baseURL)
        }
        let normalized = pathOrURL.hasPrefix("/") ? pathOrURL : "/\(pathOrURL)"
        guard let base = URL(string: baseURL) else { return nil }
        return URL(string: normalized, relativeTo: base)?.absoluteURL
    }

    // MARK: - App data (#199)

    var appDataSyncAllowed: Bool {
        config.isConfigured && !config.isDemoMode
    }

    func appDataResponse(key: String?, method: String, body: Data?) async throws -> (data: Data, status: Int) {
        // A key that holds nothing yet answers 404; that's not a failure.
        let (data, response) = try await authenticatedResponse(
            DispatcharrAppData.url(baseURL: baseURL, key: key), method: method, body: body, expectedStatusCodes: [404]
        )
        return (data, response.statusCode)
    }
}
