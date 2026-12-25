//
//  MPVRecordingMonitor.swift
//  nextpvr-apple-client
//
//  Estimates the growing duration of an in-progress recording from the HLS
//  playlist or the file size, without disrupting playback
//

import Foundation

/// Stalls at the write edge are handled by `MPVPlayerCore.checkRecordingStalled`.
/// This class only provides updated duration estimates.
nonisolated final class MPVRecordingMonitor {
    private(set) var currentURL: URL?
    private(set) var recordingStartTime: Date?
    /// The latest estimated duration. Returns 0 if no estimate is available.
    private(set) var estimatedDuration: Double = 0
    private var headers: [String: String] = [:]

    private var baselineDuration: Double = 0
    private var baselineContentLength: Double = 0
    private var baselineCaptured = false
    private var lastRefreshTime: Date = .distantPast
    private var refreshInFlight = false

    /// How often to poll the server (seconds). HEAD requests are just headers
    /// (few hundred bytes), so polling frequently is fine.
    private static let refreshInterval: TimeInterval = 2

    private var isHLS: Bool {
        guard let address = currentURL?.absoluteString.lowercased() else { return false }
        return address.hasSuffix(".m3u8") || address.contains("/hls/")
    }

    private var elapsed: Double {
        recordingStartTime.map { max(0, Date().timeIntervalSince($0)) } ?? 0
    }

    private lazy var urlSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        return URLSession(configuration: config)
    }()

    /// Start duration estimation. Call after `loadfile`.
    func start(url: URL, startTime: Date?, headers: [String: String] = [:]) {
        stop()
        currentURL = url
        recordingStartTime = startTime
        self.headers = headers
        estimatedDuration = elapsed
        lastRefreshTime = .distantPast
    }

    func stop() {
        currentURL = nil
        baselineCaptured = false
        estimatedDuration = 0
        headers = [:]
        recordingStartTime = nil
    }

    /// Call periodically (e.g. from the position-polling timer) with the
    /// current mpv duration so the monitor can capture its baseline.
    func updateBaseline(duration: Double) {
        let initial = isHLS ? max(duration, elapsed) : duration
        guard !baselineCaptured, initial > 0 else { return }
        baselineCaptured = true
        baselineDuration = initial
        estimatedDuration = initial
        if isHLS {
            fetchPlaylistDuration()
        } else {
            fetchContentLength { [weak self] in self?.baselineContentLength = $0 }
        }
    }

    /// Reset the baseline so it gets recaptured on the next `updateBaseline`
    /// call (e.g. after a stream reload).
    func resetBaseline() {
        baselineCaptured = false
    }

    /// Called every position-polling tick (~0.5s). Fires a refresh request if
    /// enough time has elapsed.
    func refreshIfNeeded() {
        guard !refreshInFlight, currentURL != nil else { return }
        if isHLS {
            estimatedDuration = max(estimatedDuration, elapsed)
        } else if baselineContentLength <= 0 || baselineDuration <= 0 {
            return
        }
        guard Date().timeIntervalSince(lastRefreshTime) >= Self.refreshInterval else { return }
        lastRefreshTime = Date()

        if isHLS {
            fetchPlaylistDuration()
        } else {
            fetchContentLength { [weak self] size in
                guard let self else { return }
                estimatedDuration = baselineDuration * size / baselineContentLength
            }
        }
    }

    // MARK: - Requests

    private func fetchPlaylistDuration() {
        fetch("GET") { [weak self] data, response in
            let header = response.value(forHTTPHeaderField: "X-Recording-Total-Duration").flatMap(Double.init) ?? 0
            let duration = header > 0
                ? header
                : data.flatMap { String(data: $0, encoding: .utf8) }.map(HLSPlaylistDuration.totalSeconds) ?? 0
            guard let self, response.isHTTPSuccess else { return }
            estimatedDuration = max(estimatedDuration, duration)
        }
    }

    private func fetchContentLength(_ use: @escaping (Double) -> Void) {
        fetch("HEAD") { _, response in
            let length = response.value(forHTTPHeaderField: "Content-Length").flatMap(Double.init) ?? 0
            if length > 0 { use(length) }
        }
    }

    private func fetch(_ method: String, _ use: @escaping (Data?, HTTPURLResponse) -> Void) {
        guard let currentURL else { return }
        var request = URLRequest(url: currentURL)
        request.httpMethod = method
        request.allHTTPHeaderFields = headers
        refreshInFlight = true
        urlSession.dataTask(with: request) { [weak self] data, response, _ in
            if let response = response as? HTTPURLResponse { use(data, response) }
            self?.refreshInFlight = false
        }.resume()
    }
}
