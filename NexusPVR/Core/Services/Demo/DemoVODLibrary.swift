//
//  DemoVODLibrary.swift
//  PVR Client
//
//  The On Demand library shown in demo mode (#17): a few movies and
//  multi-season series, none of them real.
//

import Foundation

nonisolated enum DemoVODLibrary {

    static let titles: [DemoVODTitle] = movies + series

    // MARK: - Browse

    static var counts: VODCounts {
        VODCounts(movies: movies.count, series: series.count)
    }

    static func categories(kind: VODKind) -> [VODCategory] {
        let names = Set(titles.filter { $0.kind == kind }.map(\.category)).sorted()
        return names.enumerated().map { index, name in
            VODCategory(id: (kind == .movies ? 100 : 200) + index, name: name, categoryType: kind.categoryType)
        }
    }

    /// Mirrors the server's list endpoints: name order, `search` over name,
    /// description and genre, `category` as "Name|type".
    static func page(kind: VODKind, page: Int, pageSize: Int, search: String?, category: String?) -> VODPage {
        var matches = titles.filter { $0.kind == kind }
        if let query = search?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !query.isEmpty {
            matches = matches.filter {
                [$0.name, $0.plot, $0.genre].contains { $0.lowercased().contains(query) }
            }
        }
        if let categoryName = category?.split(separator: "|").first.map(String.init), !categoryName.isEmpty {
            matches = matches.filter { $0.category == categoryName }
        }
        matches.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        let size = max(pageSize, 1)
        let start = (max(page, 1) - 1) * size
        let slice = Array(matches.dropFirst(start).prefix(size))
        return VODPage(
            items: slice.map(item),
            totalCount: matches.count,
            hasMore: start + slice.count < matches.count
        )
    }

    /// A title by its exact name, for `--demo-vod <title>`.
    static func item(named name: String) -> VODItem? {
        titles.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }.map(item)
    }

    private static func item(_ title: DemoVODTitle) -> VODItem {
        VODItem(
            itemId: title.id,
            uuid: title.uuid,
            name: title.name,
            kind: title.kind,
            description: title.plot,
            year: title.year,
            rating: title.rating,
            genre: title.genre,
            durationSecs: title.kind == .movies ? title.minutes * 60 : nil,
            episodeCount: title.kind == .series ? title.seasons.reduce(0) { $0 + $1.count } : nil,
            logo: VODLogo(id: title.id, url: title.poster, cacheURL: title.poster)
        )
    }

    // MARK: - Details

    static func movieDetail(id: Int) -> VODMovieDetail? {
        guard let title = movies.first(where: { $0.id == id }) else { return nil }
        return VODMovieDetail(
            id: title.id,
            uuid: title.uuid,
            name: title.name,
            plot: title.plot,
            year: title.year,
            genre: title.genre,
            director: title.director,
            actors: title.actors,
            country: "Canada",
            rating: title.rating,
            durationSecs: title.minutes * 60,
            cover: title.poster,
            backdrops: [title.backdrop]
        )
    }

    static func seriesDetail(id: Int) -> VODSeriesDetail? {
        guard let title = series.first(where: { $0.id == id }) else { return nil }
        return VODSeriesDetail(
            id: title.id,
            name: title.name,
            description: title.plot,
            year: title.year,
            genre: title.genre,
            rating: title.rating,
            cover: VODLogo(id: title.id, url: title.poster, cacheURL: title.poster),
            backdrops: [title.backdrop],
            seasons: VODSeriesDetail.seasons(from: episodes(of: title))
        )
    }

    private static func episodes(of title: DemoVODTitle) -> [VODEpisode] {
        title.seasons.enumerated().flatMap { seasonIndex, season in
            season.enumerated().map { episodeIndex, episode in
                let seasonNumber = seasonIndex + 1
                let episodeNumber = episodeIndex + 1
                return VODEpisode(
                    id: title.id * 1000 + seasonNumber * 100 + episodeNumber,
                    uuid: title.episodeUUID(season: seasonNumber, episode: episodeNumber),
                    name: episode.title,
                    seasonNumber: seasonNumber,
                    episodeNumber: episodeNumber,
                    description: episode.plot,
                    // One a week, a season a year.
                    airDate: String(
                        format: "%04d-%02d-%02d",
                        title.year + seasonIndex, 1 + episodeIndex / 4, 3 + (episodeIndex % 4) * 7
                    ),
                    // A minute or two either side of the usual runtime.
                    durationSecs: (title.minutes + (episodeIndex * 7 + seasonIndex * 3) % 5 - 2) * 60
                )
            }
        }
    }

    // MARK: - Watch state

    /// What the demo viewer has already watched, so the pages show resume
    /// bars and watched chips. Real positions saved on the device win.
    static let seededProgress: [String: VODProgress] = {
        let seededAt = Date(timeIntervalSince1970: 1_760_000_000)
        func progress(_ position: Int, of duration: Int) -> VODProgress {
            VODProgress(position: position, duration: duration, updatedAt: seededAt)
        }
        var seeded: [String: VODProgress] = [
            // Gave up on the car chase at 38 km/h.
            "demo-movie-5001": progress(2710, of: 107 * 60),
            "demo-movie-5004": progress(201 * 60, of: 201 * 60),
        ]
        guard let quantum = series.first(where: { $0.id == 6001 }) else { return seeded }
        // All of season one, then stopped part-way into season two.
        for episode in 1...quantum.seasons[0].count {
            seeded[quantum.episodeUUID(season: 1, episode: episode)] = progress(52 * 60, of: 52 * 60)
        }
        seeded[quantum.episodeUUID(season: 2, episode: 1)] = progress(52 * 60, of: 52 * 60)
        seeded[quantum.episodeUUID(season: 2, episode: 2)] = progress(1130, of: 52 * 60)
        return seeded
    }()

    // MARK: - Artwork

    /// `named` is a bundle file name such as "demo_vod_thermostats_poster.jpg".
    static func imageURL(named reference: String) -> URL? {
        let file = reference as NSString
        return Bundle.main.url(forResource: file.deletingPathExtension, withExtension: file.pathExtension)
    }
}
