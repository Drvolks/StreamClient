//
//  ProxyChannelStatus.swift
//  PVR Client
//
//  A channel Dispatcharr is streaming
//

import Foundation

nonisolated struct ProxyChannelStatus: Decodable, Identifiable {
    var id: String { channelId ?? streamName ?? UUID().uuidString }

    let streamName: String?
    let channelId: String?
    let channelName: String?
    let streamId: Int?
    let state: String
    let resolution: String?
    let videoCodec: String?
    let audioCodec: String?
    let audioChannels: String?
    let avgBitrate: String?
    let sourceFps: Double?
    let ffmpegSpeed: Double?
    let uptime: Double?
    let totalBytes: Int64?
    let m3uProfileName: String?
    let m3uProfileId: Int?
    let clientCount: Int?
    let clients: [ProxyClientInfo]?

    enum CodingKeys: String, CodingKey {
        case streamName = "stream_name"
        case channelId = "channel_id"
        case channelName = "channel_name"
        case streamId = "stream_id"
        case state, resolution, uptime, clients
        case videoCodec = "video_codec"
        case audioCodec = "audio_codec"
        case audioChannels = "audio_channels"
        case avgBitrate = "avg_bitrate"
        case sourceFps = "source_fps"
        case ffmpegSpeed = "ffmpeg_speed"
        case totalBytes = "total_bytes"
        case m3uProfileName = "m3u_profile_name"
        case m3uProfileId = "m3u_profile_id"
        case clientCount = "client_count"
    }

    var displayName: String {
        channelName?.nonEmpty ?? streamName?.nonEmpty ?? channelId ?? "Unknown"
    }

    /// Short name of the M3U profile. Dispatcharr 0.24.0 dropped
    /// `m3u_profile_name` from /proxy/ts/status, so `nameLookup` resolves
    /// `m3u_profile_id`; the bare id would mean nothing to the user.
    func profileLabel(nameLookup: (Int) -> String?) -> String? {
        (m3uProfileName?.nonEmpty ?? m3uProfileId.flatMap(nameLookup))?
            .replacingOccurrences(of: "Default", with: "")
            .trimmingCharacters(in: .whitespaces).nonEmpty
    }

    /// "H264 / AC3 5.1", or "N/A" when the server reports neither codec.
    var codecSummary: String {
        let audio = audioCodec.map { [$0.uppercased(), audioChannels].compactMap(\.self).joined(separator: " ") }
        return [videoCodec?.uppercased(), audio].compactMap(\.self).joined(separator: " / ").nonEmpty ?? "N/A"
    }

    /// The figures the server reports, for the Status page.
    var figures: [(label: String, value: String)] {
        let all: [(String, String?)] = [
            ("Resolution", resolution),
            ("Codecs", codecSummary),
            ("Bitrate", avgBitrate),
            ("FPS", sourceFps.map { String(format: "%.0f", $0) }),
            ("FFmpeg speed", ffmpegSpeed.map { String(format: "%.2fx", $0) }),
            ("Uptime", uptime.map(Self.durationText)),
            ("Total data", totalBytes.map(Self.dataText))
        ]
        return all.compactMap { label, value in value.map { (label, $0) } }
    }

    /// "1h 4m 12s" style elapsed time.
    static func durationText(_ seconds: Double) -> String {
        let total = Int(seconds), hours = total / 3600, minutes = total % 3600 / 60
        return [hours > 0 ? "\(hours)h" : nil, minutes > 0 ? "\(minutes)m" : nil, "\(total % 60)s"]
            .compactMap(\.self).joined(separator: " ")
    }

    /// Data sent so far, in MB below a gigabyte.
    static func dataText(_ bytes: Int64) -> String {
        let megabytes = Double(bytes) / 1_048_576
        return megabytes >= 1024 ? String(format: "%.2f GB", megabytes / 1024) : String(format: "%.2f MB", megabytes)
    }
}
