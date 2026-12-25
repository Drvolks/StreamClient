//
//  RemuxOutput.swift
//  PVR Client
//
//  The file a stream is copied into, packet by packet
//

import Foundation
import Libavcodec
import Libavformat
import Libavutil

/// Call `close()` when done with it, even after an error.
nonisolated final class RemuxOutput {
    /// Seconds of programme written.
    private(set) var seconds: Double = 0
    private(set) var bytes: Int64 = 0

    private let context: UnsafeMutablePointer<AVFormatContext>
    private let url: URL
    private let input: UnsafeMutablePointer<AVFormatContext>
    /// Stream indexes here, by index in the input.
    private var streams: [Int: Int32] = [:]
    private var hasHeader = false
    /// One timeline per stream, rebasing timestamps and absorbing the
    /// discontinuities a broadcast recording is full of.
    private var timelines: [Int: PacketTimeline] = [:]
    /// The first timestamp seen anywhere in the file: every stream starts from
    /// it, so that audio stays in sync with video.
    private var anchorSeconds: Double?
    /// Last decode timestamp written per stream, in the ticks the muxer checks
    /// them in.
    private var lastWrittenDts: [Int32: Int64] = [:]

    /// `AV_NOPTS_VALUE` is a macro, so it doesn't reach Swift. It is
    /// `0x8000000000000000` reinterpreted as a signed 64-bit integer.
    private static let noTimestamp = Int64.min
    private static let rounding = AVRounding(rawValue: AV_ROUND_NEAR_INF.rawValue | AV_ROUND_PASS_MINMAX.rawValue)

    init(_ url: URL, format: String, copying input: UnsafeMutablePointer<AVFormatContext>) throws {
        var context: UnsafeMutablePointer<AVFormatContext>?
        try RemuxError.check(avformat_alloc_output_context2(&context, nil, format, url.path), RemuxError.openOutput)
        guard let context else { throw RemuxError.openOutput("out of memory") }
        self.context = context
        self.url = url
        self.input = input
    }

    private var writesToFile: Bool {
        context.pointee.oformat.map { $0.pointee.flags & AVFMT_NOFILE == 0 } ?? false
    }

    /// Writes the end of the file, if there is a beginning.
    func close() {
        if hasHeader { av_write_trailer(context) }
        if writesToFile { avio_closep(&context.pointee.pb) }
        avformat_free_context(context)
    }

    // MARK: - Beginning

    func begin() throws {
        try addStreams()
        if writesToFile {
            try RemuxError.check(avio_open(&context.pointee.pb, url.path, AVIO_FLAG_WRITE), RemuxError.openOutput)
        }
        var options: OpaquePointer?
        defer { av_dict_free(&options) }
        if url.pathExtension == "mp4" {
            // Move the index to the front so the file is seekable from the
            // first byte — it is written to a local disk, so the extra pass at
            // trailer time is cheap.
            av_dict_set(&options, "movflags", "+faststart", 0)
        }
        try RemuxError.check(avformat_write_header(context, &options), RemuxError.openOutput)
        hasHeader = true
    }

    /// The first video stream and every audio stream. Data, subtitle and
    /// secondary video streams from a broadcast TS mux (teletext, DVB subs)
    /// have no MP4 equivalent and would only fail the header write.
    private func addStreams() throws {
        var hasVideo = false
        for index in 0..<Int(input.pointee.nb_streams) {
            guard let source = input.pointee.streams[index] else { continue }
            let type = source.pointee.codecpar.pointee.codec_type
            guard type == AVMEDIA_TYPE_AUDIO || (type == AVMEDIA_TYPE_VIDEO && !hasVideo) else { continue }
            hasVideo = hasVideo || type == AVMEDIA_TYPE_VIDEO

            guard let stream = avformat_new_stream(context, nil) else {
                throw RemuxError.openOutput("could not allocate output stream")
            }
            try RemuxError.check(
                avcodec_parameters_copy(stream.pointee.codecpar, source.pointee.codecpar), RemuxError.openOutput
            )
            // The input tag is the TS one; letting the muxer pick its own is
            // what makes the copy land in the container correctly.
            stream.pointee.codecpar.pointee.codec_tag = 0
            streams[index] = stream.pointee.index
        }
        guard !streams.isEmpty else { throw RemuxError.noPlayableStreams }
    }

    // MARK: - Packets

    /// Copies a packet of the input. One that is not from a copied stream, or
    /// that can't be placed at all (no timestamps, and nothing written yet to
    /// carry on from), is dropped: a muxer would reject it.
    func write(_ packet: UnsafeMutablePointer<AVPacket>) throws {
        let inputIndex = Int(packet.pointee.stream_index)
        guard let index = streams[inputIndex],
              let inputTimeBase = input.pointee.streams[inputIndex]?.pointee.time_base,
              let timeBase = context.pointee.streams[Int(index)]?.pointee.time_base,
              let normalized = normalize(packet, of: inputIndex, secondsPerTick: av_q2d(inputTimeBase)) else { return }

        let timestamps = PacketTimeline.enforcingIncrease(
            pts: av_rescale_q_rnd(normalized.pts, inputTimeBase, timeBase, Self.rounding),
            dts: av_rescale_q_rnd(normalized.dts, inputTimeBase, timeBase, Self.rounding),
            after: lastWrittenDts[index]
        )
        lastWrittenDts[index] = timestamps.dts

        packet.pointee.stream_index = index
        packet.pointee.pts = timestamps.pts
        packet.pointee.dts = timestamps.dts
        packet.pointee.duration = av_rescale_q(packet.pointee.duration, inputTimeBase, timeBase)
        packet.pointee.pos = -1

        // Read before writing: `av_interleaved_write_frame` takes the packet's
        // reference and leaves it blank.
        let size = Int64(packet.pointee.size)
        try RemuxError.check(av_interleaved_write_frame(context, packet)) {
            // Without what the muxer choked on, "Invalid argument" is
            // unactionable.
            .writeFailed("\($0) [stream \(index), pts \(timestamps.pts), dts \(timestamps.dts)]")
        }
        bytes += size
        seconds = max(seconds, Double(timestamps.pts) * av_q2d(timeBase))
    }

    private func normalize(
        _ packet: UnsafeMutablePointer<AVPacket>, of index: Int, secondsPerTick: Double
    ) -> PacketTimeline.Timestamps? {
        let pts = packet.pointee.pts != Self.noTimestamp ? packet.pointee.pts : nil
        let dts = packet.pointee.dts != Self.noTimestamp ? packet.pointee.dts : nil
        anchorSeconds = anchorSeconds ?? (dts ?? pts).map { Double($0) * secondsPerTick }
        let anchor = Int64((anchorSeconds ?? 0) / secondsPerTick)
        return timelines[index, default: PacketTimeline(secondsPerTick: secondsPerTick, anchor: anchor)]
            .normalize(pts: pts, dts: dts, duration: packet.pointee.duration)
    }
}
