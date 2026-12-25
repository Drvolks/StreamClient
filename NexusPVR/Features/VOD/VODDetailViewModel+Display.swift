//
//  VODDetailViewModel+Display.swift
//  PVR Client
//
//  What a title's page says
//

import Foundation

extension VODDetailViewModel {
    var posterReference: String? {
        movie?.cover ?? series?.cover?.preferredURLString ?? item.logo?.preferredURLString
    }

    var fanartReference: String? { movie?.backdrops.first ?? series?.backdrops.first }

    var overview: String? { movie?.plot ?? series?.description ?? item.description }

    /// The figures beside the poster.
    var facts: [(label: String, value: String)] {
        let year = ("Year", (movie?.year ?? series?.year ?? item.year).map(String.init))
        let facts: [(String, String?)] = switch item.kind {
        case .movies:
            [year, ("Runtime", (movie?.durationSecs ?? item.durationSecs).map(formatDuration)), ("Rating", movie?.rating ?? item.rating)]
        case .series:
            [
                (seasons.count == 1 ? "Season" : "Seasons", seasons.isEmpty ? nil : String(seasons.count)),
                ("Episodes", seasons.isEmpty ? item.episodeCount.flatMap { $0 > 0 ? String($0) : nil } : series.map { String($0.episodeCount) }),
                year
            ]
        }
        return facts.compactMap { label, value in value.map { (label, $0) } }
    }

    /// Under the figures: the genre, led by a series' rating (a movie's
    /// rating is one of the figures).
    var tagline: String? {
        [item.kind == .series ? series?.rating ?? item.rating : nil, movie?.genre ?? series?.genre ?? item.genre].dotted
    }

    var credits: [(label: String, value: String)] {
        [("Director", movie?.director), ("Cast", movie?.actors), ("Country", movie?.country)]
            .compactMap { label, value in value.map { (label, $0) } }
    }

    // MARK: - Playing

    /// What the main button plays: the movie, or the episode to pick the
    /// series up at.
    var primaryPlayable: VODPlayable? {
        switch item.kind {
        case .movies: .movie(uuid: movie?.uuid ?? item.uuid, name: item.name)
        case .series: nextEpisode.map { .episode($0, seriesName: item.name) }
        }
    }

    /// "Play", "Resume S01E02".
    var primaryTitle: String {
        let verb = primaryPlayable.flatMap { resumePosition(for: $0.uuid) } == nil ? "Play" : "Resume"
        return [verb, item.kind == .series ? nextEpisode?.code : nil].compactMap(\.self).joined(separator: " ")
    }

    /// "42 min left" beside a part-watched title.
    func remainingText(for uuid: String) -> String? {
        guard let progress = progress(for: uuid), progress.hasResumePosition else { return nil }
        return "\(max((progress.duration - progress.position) / 60, 1)) min left"
    }

    /// Automatic leaves the choice to the server's account priority.
    var streamOptions: [(label: String, value: Int?)] {
        [("Automatic", nil)] + streams.map { ($0.label, $0.id) }
    }

    func summary(of season: VODSeason) -> String {
        let watched = watchedCount(in: season)
        return season.episodes.count.counted("episode") + (watched > 0 ? " · \(watched) watched" : "")
    }
}
