//
//  MediaRemuxer.swift
//  NexusPVR
//
//  Stream-copy remux of a network stream into a local file, using the
//  libavformat that already ships with MPVKit.
//

import Foundation
import Libavcodec
import Libavformat
import Libavutil

/// Pulls an HTTP stream and writes it to disk as a seekable file, copying the
/// packets through untouched (no decode, no encode).
///
/// This is what makes an offline copy of a Dispatcharr catch-up programme
/// possible at all: the catch-up proxy serves raw, unindexed MPEG-TS with no
/// file extension (see `MPVPlayerCore.loadURL`), which is neither seekable nor
/// something QuickTime will open. Remuxing into MP4 gives a real index, and
/// because nothing is re-encoded the job runs as fast as the server delivers
/// bytes rather than at playback speed.
///
/// `av_read_frame` blocks, so the whole job runs on its own queue and the async
/// entry point bridges it back. Cancellation goes through libavformat's
/// interrupt callback, the only way to break out of a blocking network read.
nonisolated final class MediaRemuxer: @unchecked Sendable {
    typealias Result = (url: URL, seconds: Double, bytes: Int64)

    /// Containers tried in order. MP4 is what a download should be; Matroska
    /// is a last resort for a codec the MP4 muxer has no tag for, so that an
    /// exotic broadcast stream produces a playable file instead of nothing.
    /// Everything seen so far — including the MPEG-2 audio common on European
    /// DVB feeds — goes into MP4 happily.
    private static let containers: [(format: String, ext: String)] = [("mp4", "mp4"), ("matroska", "mkv")]

    /// How often progress is reported back. Fine-grained enough for a smooth
    /// progress bar, coarse enough not to hop to the main actor per packet.
    private static let progressInterval: TimeInterval = 0.5

    /// The same resilience the player asks of mpv (`stream-lavf-o` in
    /// MPVPlayerCore): survive a dropped connection mid-programme rather than
    /// losing a half-hour download to one blip.
    private static let networkOptions = [
        "reconnect": "1", "reconnect_streamed": "1", "reconnect_delay_max": "3", "rw_timeout": "30000000"
    ]

    private let queue = DispatchQueue(label: "com.nexuspvr.remux", qos: .utility)
    private let lock = NSLock()
    private var cancelled = false

    /// Aborts a running job. Safe to call from any thread, including while
    /// `av_read_frame` is blocked on the network.
    func cancel() {
        lock.withLock { cancelled = true }
    }

    var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    /// Remuxes `input` into `outputDirectory/<baseName>.<ext>`. The extension
    /// depends on the container that accepts the codecs.
    ///
    /// - Parameters:
    ///   - input: the stream URL. Any protocol libavformat understands; in
    ///     practice `http(s)`.
    ///   - headers: auth headers, e.g. `DispatcherClient.streamAuthHeaders()`.
    ///   - stopAfterSeconds: stop once this much programme has been written.
    ///     `nil` runs to the end of the stream. Required for catch-up, whose
    ///     archive extends far past the programme — see `DownloadPolicy`.
    ///   - onProgress: called on an arbitrary queue at most twice a second.
    func run(
        input: URL,
        headers: [String: String],
        outputDirectory: URL,
        baseName: String,
        stopAfterSeconds: Double?,
        onProgress: @escaping @Sendable (Double, Int64) -> Void
    ) async throws -> Result {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Swift.Result {
                    var lastError: Error = RemuxError.noPlayableStreams
                    for container in Self.containers {
                        let output = outputDirectory.appendingPathComponent("\(baseName).\(container.ext)")
                        do {
                            return try self.remux(
                                input, headers: headers, to: output, format: container.format,
                                stopAfterSeconds: stopAfterSeconds, onProgress: onProgress
                            )
                        } catch {
                            try? FileManager.default.removeItem(at: output)
                            lastError = error
                            // Only a muxer rejecting the codec set is worth
                            // retrying in another container; a dead network or
                            // a cancelled job would fail the same way twice.
                            guard case RemuxError.openOutput = error else { break }
                        }
                    }
                    throw lastError
                })
            }
        }
    }

    // MARK: - The blocking job

    private func remux(
        _ url: URL, headers: [String: String], to file: URL, format: String,
        stopAfterSeconds: Double?, onProgress: @Sendable (Double, Int64) -> Void
    ) throws -> Result {
        // Cancelled before the first byte: bail out with the right error rather
        // than letting the interrupt callback surface as an open failure.
        if isCancelled { throw RemuxError.cancelled }

        let input = try open(url, headers: headers)
        defer {
            var context: UnsafeMutablePointer<AVFormatContext>? = input
            avformat_close_input(&context)
        }
        try RemuxError.check(avformat_find_stream_info(input, nil), RemuxError.openInput)

        let output = try RemuxOutput(file, format: format, copying: input)
        defer { output.close() }
        try output.begin()

        var packet = av_packet_alloc()
        defer { av_packet_free(&packet) }
        guard let packet else { throw RemuxError.writeFailed("out of memory") }

        var lastReport = Date.distantPast
        // Until the end of the stream, or until the interrupt callback fires.
        while !isCancelled, av_read_frame(input, packet) >= 0 {
            defer { av_packet_unref(packet) }
            try output.write(packet)
            if DownloadPolicy.shouldStop(writtenSeconds: output.seconds, expectedDuration: stopAfterSeconds) { break }
            if Date().timeIntervalSince(lastReport) >= Self.progressInterval {
                lastReport = Date()
                onProgress(output.seconds, output.bytes)
            }
        }
        if isCancelled { throw RemuxError.cancelled }
        onProgress(output.seconds, output.bytes)
        return (file, output.seconds, output.bytes)
    }

    private func open(_ url: URL, headers: [String: String]) throws -> UnsafeMutablePointer<AVFormatContext> {
        var context = avformat_alloc_context()
        // The interrupt callback is libavformat's only cancellation point: it
        // is polled from inside blocking reads, and returning non-zero unwinds
        // them. `self` outlives the job, which is what makes the unretained
        // pointer safe.
        context?.pointee.interrupt_callback = AVIOInterruptCB(
            callback: { opaque in
                guard let opaque else { return 0 }
                return Unmanaged<MediaRemuxer>.fromOpaque(opaque).takeUnretainedValue().isCancelled ? 1 : 0
            },
            opaque: Unmanaged.passUnretained(self).toOpaque()
        )
        var options: OpaquePointer?
        defer { av_dict_free(&options) }
        if !headers.isEmpty {
            av_dict_set(&options, "headers", headers.map { "\($0.key): \($0.value)\r\n" }.joined(), 0)
        }
        for (name, value) in Self.networkOptions { av_dict_set(&options, name, value, 0) }

        try RemuxError.check(avformat_open_input(&context, url.absoluteString, nil, &options), RemuxError.openInput)
        guard let context else { throw RemuxError.openInput("out of memory") }
        return context
    }
}
