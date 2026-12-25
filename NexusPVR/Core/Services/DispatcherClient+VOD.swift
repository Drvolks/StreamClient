//
//  DispatcherClient+VOD.swift
//  DispatcherPVR
//
//  On Demand catalogue and streams (#17)
//

import Foundation

extension DispatcherClient {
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
        let response: DispatcharrListResponse<VODItem> = try await authenticatedRequest(
            DispatcharrVODRequest.listURL(baseURL: baseURL, kind: kind, page: 1, pageSize: 1)
        )
        return response.count ?? response.allItems.count
    }

    func getVODCategories(kind: VODKind) async throws -> [VODCategory] {
        guard !config.isDemoMode else { return DemoVODLibrary.categories(kind: kind) }
        let categories: [VODCategory] = try await fetchAllPages(DispatcharrVODRequest.categoriesURL(baseURL: baseURL, kind: kind))
        return categories
            .filter { $0.categoryType == kind.categoryType && $0.isEnabled }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func getVODItems(kind: VODKind, page: Int, pageSize: Int, search: String?, category: String?) async throws -> VODPage {
        guard !config.isDemoMode else {
            return DemoVODLibrary.page(kind: kind, page: page, pageSize: pageSize, search: search, category: category)
        }
        let response: DispatcharrListResponse<VODItem> = try await authenticatedRequest(DispatcharrVODRequest.listURL(
            baseURL: baseURL, kind: kind, page: page, pageSize: pageSize, search: search, category: category
        ))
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
        return try await authenticatedRequest(DispatcharrVODRequest.movieDetailURL(baseURL: baseURL, id: id))
    }

    func getVODSeriesDetail(id: Int) async throws -> VODSeriesDetail {
        if config.isDemoMode {
            guard let detail = DemoVODLibrary.seriesDetail(id: id) else { throw PVRClientError.invalidResponse }
            return detail
        }
        return try await authenticatedRequest(DispatcharrVODRequest.seriesDetailURL(baseURL: baseURL, id: id))
    }

    func getVODStreams(kind: VODKind, id: Int) async throws -> [VODStream] {
        guard !config.isDemoMode else { return [] }
        return try await authenticatedRequest(DispatcharrVODRequest.streamsURL(baseURL: baseURL, kind: kind, id: id))
    }

    func vodStreamURL(for playable: VODPlayable, stream: VODStream?) throws -> URL {
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }
        guard let url = DispatcharrVODRequest.streamURL(baseURL: baseURL, for: playable, stream: stream) else {
            throw PVRClientError.invalidResponse
        }
        return url
    }

    func vodImageURL(_ reference: String?) -> URL? {
        guard let reference = reference?.nonBlank else { return nil }
        guard !config.isDemoMode else { return DemoVODLibrary.imageURL(named: reference) }
        return absoluteURL(from: reference)
    }
}
