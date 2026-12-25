//
//  NextPVRClient+LiveStreaming.swift
//  nextpvr-apple-client
//
//  Live streams and their server-side timeshift buffer
//

import Foundation

extension NextPVRClient {
    /// How long to wait for the server-side buffer to fill before opening the
    /// stream anyway.
    private static let liveStreamReadyTimeout: TimeInterval = 5
    /// Buffer-state polling cadence, matching Kodi's `LeaseWorker`.
    private static let streamInfoInterval: TimeInterval = 10

    /// Picks the quality to request for this stream.
    ///
    /// The cellular choice is honoured literally rather than only when it is
    /// lower: it is an explicit per-network setting, and second-guessing it
    /// would make the picker mean different things on different networks.
    ///
    /// Evaluated once, when the stream opens. Moving between Wi-Fi and cellular
    /// mid-programme doesn't re-negotiate — that would mean tearing down and
    /// restarting playback under the user.
    nonisolated static func effectiveStreamQuality(
        usual: StreamQuality,
        cellular: StreamQuality?,
        onMeteredNetwork: Bool
    ) -> StreamQuality {
        guard onMeteredNetwork, let cellular else { return usual }
        return cellular
    }

    /// Opens a live stream using NextPVR's client-timeshift protocol:
    /// `channel.stream.start` registers a server-side timeshift buffer for this
    /// session, which is what makes `channel.stream.info` renewals valid (issue #120).
    ///
    /// The alternative "realtime" shape (`client=<device>-<uuid>`, no stream.start)
    /// has no renewal mechanism at all — the server reclaims the tuner 15s after the
    /// client stops reading, which is exactly what happens when mpv pauses behind its
    /// demuxer cache. Kodi makes the same split in `OpenLiveStream`; `client` being the
    /// SID rather than a device name is what its timeshift path sends.
    func liveStreamURL(channelId: Int) async throws -> URL {
        streamQualityNotice = nil
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }

        // Release any previous stream before rotating the SID, otherwise the old
        // handle lingers until the server times it out and may hold a tuner.
        if let openLiveStreamURL {
            NotificationCenter.default.post(name: .liveStreamWillStop, object: openLiveStreamURL)
        }
        await stopLiveStream()
        let sid = try await refreshSessionForStreaming()
        liveStreamSID = sid

        // A transcoded stream is a different protocol, not a parameter on this
        // one: HLS off `channel.transcode.m3u8` rather than a raw transport
        // stream off `/live`. Falls through to the direct path when the server
        // can't transcode, so a misconfigured or overloaded server still plays.
        let prefs = UserPreferences.load()
        let quality = streamQualityOverride ?? Self.effectiveStreamQuality(
            usual: prefs.streamQuality,
            cellular: prefs.cellularStreamQuality,
            onMeteredNetwork: connection.networkPath.prefersReducedData
        )
        // Say so when the metered-network rule changed the quality, so a picture
        // that looks worse than usual has a visible reason.
        if streamQualityOverride == nil, quality != prefs.streamQuality {
            streamQualityNotice = "On a metered network — playing at \(quality.label)."
        }

        if let profile = quality.profileName {
            if let url = await startTranscodedStream(channelId: channelId, profile: profile, sid: sid) {
                openLiveStreamURL = url
                return url
            }
            // Every reason for landing here is logged in detail by
            // `startTranscodedStream`; this is the one-line version the player
            // shows, so a dropped quality setting is never silent.
            streamQualityNotice = "The server couldn't transcode to \(profile) — "
                + "playing at original quality."
        }

        // Degrade to the realtime shape if the server won't start a timeshift
        // stream (older NextPVR, no free tuner). Playback still works; it just
        // can't survive a long pause, which is the pre-existing behaviour.
        let timeshifted = await startLiveStream(channelId: channelId)
        activeLiveChannelId = timeshifted ? channelId : nil
        guard let url = connection.url("/live", query: [
            ("channeloid", String(channelId)), ("client", timeshifted ? sid : "\(deviceName)-\(sid)"), ("sid", sid)
        ]) else {
            throw PVRClientError.invalidResponse
        }
        activeLiveStreamURL = timeshifted ? url : nil
        openLiveStreamURL = url
        return url
    }

    /// URL that replays the timeshift buffer from `byteOffset`, for seeking within
    /// a live stream. NextPVR can't seek an open `/live` response, so the player has
    /// to reopen at an offset — the same thing `ClientTimeShift::Seek` does. The
    /// trailing `-` makes it an open-ended range.
    ///
    /// Returns nil when the stream isn't timeshifted, i.e. there's nothing to seek in.
    func liveStreamSeekURL(byteOffset: Int64) -> URL? {
        guard let base = activeLiveStreamURL,
              var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var items = (components.queryItems ?? []).filter { $0.name != "seek" }
        items.append(URLQueryItem(name: "seek", value: "\(max(0, byteOffset))-"))
        components.queryItems = items
        return components.url
    }

    /// Registers the server-side timeshift buffer and waits briefly for it to hold
    /// enough data to be playable. Kodi waits for 50KB before opening the stream;
    /// we cap the wait so a slow tuner can't stall the UI — mpv copes with an early
    /// open, it just buffers a little longer.
    ///
    /// Returns whether the timeshift stream was registered. A failure is not fatal:
    /// the caller falls back to a plain realtime stream.
    private func startLiveStream(channelId: Int) async -> Bool {
        do {
            try await streamAction("channel.stream.start", params: ["channel_id": String(channelId)])
        } catch {
            print("[NextPVR] channel.stream.start failed, falling back to realtime "
                + "stream (no pause keepalive): \(error.localizedDescription)")
            return false
        }

        isStartingLiveStream = true
        defer { isStartingLiveStream = false }
        lastStreamInfoAt = .distantPast

        let deadline = Date().addingTimeInterval(Self.liveStreamReadyTimeout)
        while Date() < deadline {
            if let info = try? await fetchStreamInfo(), info.streamLength > 50_000 {
                break
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return true
    }

    /// True while a timeshift handle or a transcode is open on the server. Guards
    /// the foreground re-authentication, which would otherwise rotate the SID that
    /// owns it — the transcode playlist URL carries the SID too, so re-auth would
    /// break a transcoded stream just as surely as a direct one.
    var hasActiveLiveStream: Bool { activeLiveChannelId != nil || activeTranscodeChannelId != nil }

    func stopLiveStream(openedAt url: URL) async {
        guard url == openLiveStreamURL else { return }
        await stopLiveStream()
    }

    /// Releases the server-side timeshift buffer so the tuner is freed immediately
    /// rather than after the 15s renewal timeout. Best-effort: teardown must not
    /// throw or block.
    private func stopLiveStream() async {
        guard !config.isDemoMode else { return }
        openLiveStreamURL = nil
        if activeTranscodeChannelId != nil {
            await stopTranscodedStream()
            // A direct stream found now would be the next one, opened meanwhile.
            return
        }
        guard activeLiveChannelId != nil else { return }
        activeLiveChannelId = nil
        activeLiveStreamURL = nil
        _ = try? await streamAction("channel.stream.stop")
    }

    /// Issues one of the `channel.stream.*` or `channel.transcode.*` methods.
    /// NextPVR only routes these under `/service` (not `/services/service` like
    /// every other method here, which answers 404) and answers raw XML.
    @discardableResult
    func streamAction(_ method: String, params: [String: String] = [:]) async throws -> Data {
        guard let sid = liveStreamSID else { throw PVRClientError.sessionExpired }
        let query = [("method", method), ("sid", sid)] + params.map { ($0.key, $0.value) }
        guard let url = connection.url("/service", query: query) else {
            throw PVRClientError.invalidResponse
        }
        let (data, response) = try await connection.data(from: url)
        if let status = response.httpStatus, !status.isHTTPSuccess {
            throw PVRClientError.apiError("\(method) failed with HTTP \(status)")
        }
        return data
    }

    /// Renews the live stream handle. NextPVR expires a live stream (releasing the
    /// tuner and deleting the timeshift buffer) if the client goes 15 seconds without
    /// a renewal, which is what happens once mpv stops reading the socket on pause.
    ///
    /// `channel.transcode.lease` is the renewal — `channel.stream.info` only reports
    /// state, so polling it alone lets the stream expire mid-playback. Kodi's
    /// `LeaseWorker` sends the lease every 7s and stream.info every 10s; this mirrors
    /// that, with the info call throttled since it's only for buffer state.
    ///
    /// Deliberately never rotates the SID: the renewal has to target the session that
    /// opened `/live` (`liveStreamSID`), so calling `refreshSessionForStreaming()` here
    /// would orphan the handle we're trying to keep alive.
    @discardableResult
    func renewLiveStream() async throws -> LiveStreamInfo? {
        guard !config.isDemoMode else { return nil }
        // A transcoded stream renews itself: the player's playlist and segment
        // requests are what keep it alive, and there is no timeshift buffer to
        // report on. Kodi's `TranscodedBuffer` skips both calls for the same
        // reason — sending them here would just 404 every tick.
        guard activeTranscodeChannelId == nil else { return nil }
        // Nothing to renew when the stream fell back to realtime — the server would
        // just 404, once every keepalive tick.
        guard activeLiveChannelId != nil || isStartingLiveStream else { return nil }

        // Tolerate a failed lease rather than dropping out of the loop: a server that
        // doesn't implement it shouldn't stop us fetching buffer state.
        do {
            try await streamAction("channel.transcode.lease")
        } catch {
            print("[NextPVR] channel.transcode.lease failed: \(error.localizedDescription)")
        }

        guard Date().timeIntervalSince(lastStreamInfoAt) >= Self.streamInfoInterval else {
            return nil
        }
        lastStreamInfoAt = Date()
        return try await fetchStreamInfo()
    }

    /// Fetches the timeshift buffer state. Reports only — does not renew the
    /// handle. Throws on a 404: the server already dropped the stream.
    @discardableResult
    private func fetchStreamInfo() async throws -> LiveStreamInfo? {
        // An unparseable body isn't fatal; it just means no buffer state this tick.
        Self.parseStreamInfo(try await streamAction("channel.stream.info"))
    }

    /// Parses the `<map>` document returned by `channel.stream.info`. This method
    /// answers with raw XML rather than the usual JSON method response, so it can't
    /// go through `request(_:params:)`.
    nonisolated static func parseStreamInfo(_ data: Data) -> LiveStreamInfo? {
        guard let fields = XMLFields(data), let duration = fields.texts["stream_duration"].flatMap(Int64.init),
              let length = fields.texts["stream_length"].flatMap(Int64.init) else { return nil }
        return LiveStreamInfo(streamDurationMs: duration, streamLength: length, isComplete: fields.isTrue("complete"))
    }
}
