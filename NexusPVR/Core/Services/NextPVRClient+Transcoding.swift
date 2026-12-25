//
//  NextPVRClient+Transcoding.swift
//  nextpvr-apple-client
//
//  Server-side transcoding of live streams
//

import Foundation

extension NextPVRClient {
    /// How long to wait for the server to spin up a transcode before giving up
    /// and falling back to the direct stream. Starting ffmpeg and filling the
    /// first HLS segments is slower than opening a tuner, so this is generous.
    private static let transcodeReadyTimeout: TimeInterval = 30
    /// Cadence of the `channel.transcode.status` poll, matching Kodi's.
    private static let transcodeStatusInterval: Duration = .seconds(1)

    /// Asks the server to transcode a channel and returns the HLS playlist URL
    /// once it is playable, or nil if it never becomes playable.
    ///
    /// NextPVR only transcodes when a client asks: `channel.transcode.initiate`
    /// starts ffmpeg with a named server-side profile (`720p`, `480p`, …),
    /// `channel.transcode.status` counts to 100 while it fills the first
    /// segments, and the stream is then served as HLS from
    /// `channel.transcode.m3u8`. This is Kodi's `Transcoded` streaming method.
    ///
    /// Returning nil is not an error — the caller falls back to the direct
    /// stream, which is worse for bandwidth but always works.
    func startTranscodedStream(channelId: Int, profile: String, sid: String) async -> URL? {
        do {
            let response = try await streamAction("channel.transcode.initiate", params: [
                "force": "true",
                "channel_id": String(channelId),
                "profile": profile
            ])
            // NextPVR rejects an undefined profile with `<rsp stat="fail">` at
            // HTTP 200, so the status code alone doesn't say the transcode
            // started, and `PVRConnection` records no body for a 200. Log the
            // answer either way — a silent fallback is indistinguishable from
            // the feature not working at all.
            if let failure = Self.transcodeFailure(response) {
                logTranscode("initiate refused profile '\(profile)': \(failure). "
                    + "Falling back to the direct stream.", isSuccess: false)
                return nil
            }
            logTranscode("initiate accepted profile '\(profile)' for channel \(channelId)",
                         isSuccess: true)
        } catch {
            logTranscode("initiate failed: \(error.localizedDescription). "
                + "Falling back to the direct stream.", isSuccess: false)
            return nil
        }

        // Claim the session now: the transcode has to be stopped even if it
        // never becomes playable, or it holds the tuner until the server times out.
        activeTranscodeChannelId = channelId

        var lastPercentage = -1
        let deadline = Date().addingTimeInterval(Self.transcodeReadyTimeout)
        while Date() < deadline {
            do {
                let data = try await streamAction("channel.transcode.status")
                // A transcode whose ffmpeg died reports `stat="fail"` here too,
                // with no <percentage> — stop rather than waiting out the timeout.
                if let failure = Self.transcodeFailure(data) {
                    logTranscode("transcode failed after starting: \(failure). "
                        + "Falling back to the direct stream.", isSuccess: false)
                    break
                }
                guard let progress = Self.parseTranscodeStatus(data) else {
                    logTranscode("status was unparseable: "
                        + "\((String(data: Data(data.prefix(256)), encoding: .utf8) ?? "<unreadable>").trimmingCharacters(in: .whitespacesAndNewlines))",
                        isSuccess: false)
                    try? await Task.sleep(for: Self.transcodeStatusInterval)
                    continue
                }
                if progress.percentage != lastPercentage {
                    lastPercentage = progress.percentage
                    logTranscode("status \(progress.percentage)%\(progress.isFinal ? " (final)" : "")", isSuccess: true)
                }
                if progress.isReady {
                    if let url = connection.url("/service", query: [("method", "channel.transcode.m3u8"), ("sid", sid)]) {
                        logTranscode("ready — playing \(profile) HLS stream", isSuccess: true)
                        return url
                    }
                    break
                }
                if progress.hasFailed {
                    logTranscode("stalled at \(progress.percentage)% — the server stopped making "
                        + "progress. It may be unable to transcode \(profile) in real time, or the "
                        + "transcoder is not configured. Falling back to the direct stream.",
                        isSuccess: false)
                    break
                }
            } catch {
                logTranscode("status request failed: \(error.localizedDescription)", isSuccess: false)
            }
            try? await Task.sleep(for: Self.transcodeStatusInterval)
        }

        if lastPercentage < 100 {
            logTranscode("gave up after \(Int(Self.transcodeReadyTimeout))s at \(lastPercentage)%. "
                + "Falling back to the direct stream.", isSuccess: false)
        }
        await stopTranscodedStream()
        return nil
    }

    /// Records a step of the transcode negotiation in the in-app event log
    /// (Settings > Event Log) as well as the console. These steps decide whether
    /// the user's chosen quality is honoured or silently dropped, so they have to
    /// be visible without a debugger attached.
    private func logTranscode(_ message: String, isSuccess: Bool) {
        print("[NextPVR] transcode: \(message)")
        connection.log("TRANSCODE", "/service?method=channel.transcode.*", message, success: isSuccess)
    }

    /// Releases the server-side transcode so ffmpeg exits and the tuner is freed
    /// immediately. Best-effort: teardown must not throw or block.
    func stopTranscodedStream() async {
        guard activeTranscodeChannelId != nil else { return }
        activeTranscodeChannelId = nil
        _ = try? await streamAction("channel.transcode.stop")
    }

    /// Reads a refusal out of any `channel.transcode.*` response, returning the
    /// server's own wording, or nil when the response is not a refusal.
    ///
    /// NextPVR reports these at HTTP 200: it accepts the request, spawns ffmpeg,
    /// and only then discovers the encode cannot run — a missing streaming
    /// profile, or a hardware encoder it can't open. Reading the body is the
    /// only way to tell a started transcode from a dead one.
    nonisolated static func transcodeFailure(_ data: Data) -> String? {
        guard let answer = XMLFields(data)?.attributes, answer["rsp"]?["stat"] == "fail" else { return nil }
        let message = answer["err"]?["msg"] ?? "no message"
        return answer["err"]?["code"].map { "\(message) (err \($0))" } ?? message
    }

    /// Parses the document returned by `channel.transcode.status`. Like the other
    /// `/service` stream methods it answers raw XML, so it can't go through
    /// `request(_:params:)`.
    ///
    /// `percentage` counts up to 100 as the server spins up ffmpeg and fills the
    /// first HLS segments; the stream is only playable at 100. `final` means the
    /// server has stopped making progress, so a `final` document short of 100 is
    /// a failed transcode, not a slow one — the same reading Kodi's
    /// `TranscodedBuffer::TranscodeStatus` applies.
    nonisolated static func parseTranscodeStatus(_ data: Data) -> TranscodeProgress? {
        guard let fields = XMLFields(data), let percentage = fields.texts["percentage"].flatMap({ Int($0) }) else { return nil }
        return TranscodeProgress(percentage: percentage, isFinal: fields.isTrue("final"))
    }
}
