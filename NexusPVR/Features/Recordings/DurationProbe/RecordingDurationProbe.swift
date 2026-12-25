//
//  RecordingDurationProbe.swift
//  PVR Client
//
//  Reads a few parts of a recording's file to learn how long it really plays
//

import AVFoundation
import Foundation

nonisolated struct RecordingDurationProbe: Sendable {
    let url: URL
    /// Auth headers for the stream.
    let headers: [String: String]
    /// Seconds the server says it recorded, to choose between the readings
    /// of a broken timeline.
    let expected: Int

    /// The MKV and MP4 headers hold the duration in their first 64 KB.
    private static let header: ClosedRange<Int64> = 0...65_535
    private static let chunkSize: Int64 = 2_097_152

    @concurrent
    func mp4Duration() async throws -> DurationProbeResult {
        let (data, _) = try await fetch(Self.header)
        return MP4Header.duration(in: data).map { .detected($0) }
            ?? .inconclusive(reason: "could not extract MP4 duration")
    }

    @concurrent
    func mkvDuration() async throws -> DurationProbeResult {
        // A recording whose MKV was never written redirects to its HLS
        // playlist; the delegate keeps the auth headers across that hop.
        let redirect = RedirectDelegate(headers: headers)
        var (data, response) = try await fetch(Self.header, delegate: redirect)
        let isPlaylist = HLSPlaylistDuration.isPlaylist(data)
        if isPlaylist, response.httpStatus == 206 {
            // Only part of the playlist came back; its length needs all of it.
            (data, response) = try await fetch(delegate: redirect)
        }
        let seconds = isPlaylist ? HLSPlaylistDuration.finishedSeconds(in: data) : MKVHeader.duration(in: data)
        return seconds.map { .detected($0) } ?? .inconclusive(reason: "could not extract MKV duration")
    }

    /// A transport stream has no header: its length is the gap between its
    /// first and last timestamps.
    @concurrent
    func transportStreamDuration() async throws -> DurationProbeResult {
        guard let size = try await fileSize(), size > 4_000_000 else {
            return .inconclusive(reason: "could not determine file size or too small")
        }
        let (head, response) = try await fetch(0...Self.chunkSize - 1)
        let tail: Data
        if response.httpStatus == 206 {
            tail = try await fetch(size - Self.chunkSize...size - 1).0
        } else if Int64(head.count) >= size {
            // The server ignored the range and sent the whole file.
            tail = head
        } else {
            return .unverifiable(reason: "no range requests, only the first \(head.count) of \(size) bytes were kept")
        }

        let headSamples = MPEGTSTimestamps.samples(in: head)
        if let seconds = MPEGTSTimestamps.duration(
            head: headSamples, tail: MPEGTSTimestamps.samples(in: tail), expected: expected
        ) {
            return seconds > 0 ? .detected(seconds) : .inconclusive(reason: "lasts 0s")
        }
        if let first = headSamples.first, let seconds = try await sampledDuration(from: first, fileSize: size) {
            return .detected(seconds)
        }
        if let seconds = await assetDuration() {
            return .detected(seconds)
        }
        return .unverifiable(reason: "could not extract PTS timestamps [status=\(response.httpStatus ?? 0) "
            + "head: \(MPEGTSTimestamps.summary(of: head)) tail: \(MPEGTSTimestamps.summary(of: tail))]")
    }

    // MARK: - Transport stream fallbacks

    /// The best gap between `first` and timestamps read along the file.
    private func sampledDuration(from first: MPEGTSTimestamps.Sample, fileSize: Int64) async throws -> Int? {
        let length = min(1_048_576, max(188 * 3000, fileSize / 20))
        var timestamps: [UInt64] = []
        for fraction in [0.15, 0.30, 0.45, 0.60, 0.75, 0.90] {
            let start = max(0, Int64(Double(fileSize - length) * fraction))
            let end = min(fileSize, start + length) - 1
            guard end > start else { continue }
            let (chunk, response) = try await fetch(start...end)
            guard response.httpStatus == 206 else { continue }
            timestamps += MPEGTSTimestamps.samples(in: chunk).filter { $0.pid == first.pid }.map(\.pts)
        }
        return MPEGTSTimestamps.duration(from: [first.pts], to: timestamps, expected: expected)
    }

    private func assetDuration() async -> Int? {
        let asset = AVURLAsset(
            url: url, options: headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers]
        )
        guard let seconds = try? await asset.load(.duration).seconds, seconds.isFinite, seconds > 0 else { return nil }
        return Int(seconds.rounded())
    }

    // MARK: - Requests

    private func request(_ bytes: ClosedRange<Int64>? = nil) -> URLRequest {
        var request = URLRequest(url: url)
        request.allHTTPHeaderFields = headers
        if let bytes {
            request.setValue("bytes=\(bytes.lowerBound)-\(bytes.upperBound)", forHTTPHeaderField: "Range")
        }
        return request
    }

    private func fetch(
        _ bytes: ClosedRange<Int64>? = nil,
        keeping maxBytes: Int = RecordingsViewModel.maxProbeResponseBytes,
        delegate: RedirectDelegate? = nil
    ) async throws -> (Data, URLResponse) {
        try await RecordingsViewModel.fetchCapped(request(bytes), maxBytes: maxBytes, delegate: delegate)
    }

    /// From a HEAD request or, when that doesn't say, a one-byte range.
    private func fileSize() async throws -> Int64? {
        var head = request()
        head.httpMethod = "HEAD"
        let (_, response) = try await URLSession.shared.data(for: head)
        if let size = response.header("Content-Length").flatMap({ Int64($0) }) { return size }
        let (_, ranged) = try await fetch(0...0, keeping: 0)
        return ranged.header("Content-Range")?.split(separator: "/").last.flatMap { Int64($0) }
    }
}
