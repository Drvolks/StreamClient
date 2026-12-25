//
//  DispatcherClient+LiveStreaming.swift
//  DispatcherPVR
//
//  Live stream URLs, output profiles and HLS sessions
//

import Foundation

extension DispatcherClient {
    func liveStreamURL(channelId: Int) async throws -> URL {
        streamQualityNotice = nil
        guard !config.isDemoMode else { return DemoDataProvider.demoVideoURL }

        // Free the previous channel's HLS session before opening another (#193).
        await stopLiveStream()

        let baseStreamURL = try baseLiveStreamURL(channelId: channelId)

        // Output Profile (#161): validated against the server's active list on
        // every play so a deleted or deactivated profile degrades to the
        // original stream with a visible reason instead of a silent no-op.
        let resolution = await resolveOutputProfile(selectedId: UserPreferences.load().outputProfileId)
        if let notice = resolution.notice {
            streamQualityNotice = notice
            connection.log("GET", "/proxy/ts/stream (output profile fallback)", notice, success: false)
        }
        let profiledURL = DispatcharrOutputProfile.applying(profileId: resolution.profileId, to: baseStreamURL)

        // Live TV format (#193), only on servers with HLS output: older ones
        // keep exactly the URLs they always got.
        guard await ensureHLSSupportProbed() == true else { return profiledURL }
        let format = await resolvedLiveStreamFormat()
        let formattedURL = DispatcharrHLS.applying(format: format, to: profiledURL)
        guard format == .hls else { return formattedURL }
        return await openHLSSession(at: formattedURL)
    }

    /// The format to ask for now: Auto looks at the current network, Server
    /// default at what Dispatcharr would pick (#204).
    private func resolvedLiveStreamFormat() async -> LiveStreamFormat {
        let choice = UserPreferences.load().liveStreamFormat
        var serverChoice: LiveStreamFormat?
        if choice == .serverDefault {
            serverChoice = serverOutputFormat
            if serverChoice == nil { serverChoice = await refreshServerOutputFormat() }
        }
        return DispatcharrLiveFormat.resolve(
            choice, onExpensiveNetwork: connection.networkPath.isExpensive, serverChoice: serverChoice
        )
    }

    /// Reads the user's Output Format override and the server default, and
    /// caches what they resolve to. nil when either can't be read, which
    /// plays MPEG-TS until the next try.
    @discardableResult
    func refreshServerOutputFormat() async -> LiveStreamFormat? {
        guard config.isConfigured, !config.isDemoMode else { return nil }
        do {
            let user: DispatcharrUserOutputFormat = try await authenticatedRequest(connection.url("/api/accounts/users/me/"))
            let settings: [DispatcharrCoreSetting] = try await fetchAllPages(connection.url("/api/core/settings/"))
            let serverDefault = settings.first { $0.key == DispatcharrCoreSetting.streamSettingsKey }?.defaultOutputFormat
            serverOutputFormat = DispatcharrLiveFormat.serverChoice(userOverride: user.outputFormat, serverDefault: serverDefault)
            return serverOutputFormat
        } catch {
            print("[Dispatcharr] Server output format unavailable: \(error.localizedDescription)")
            return nil
        }
    }

    /// The live URL before any output-profile query is applied — the exact
    /// URLs the app used before #161.
    private func baseLiveStreamURL(channelId: Int) throws -> URL {
        let path: String
        if useOutputEndpoints && hasXCCredentials {
            path = "/live/\(config.username)/\(config.password.urlEncoded(.urlPathAllowed))/\(channelId)"
        } else if let uuid = channelIndex.uuids[channelId] {
            // Proxy stream uses channel UUID, no auth needed (HDHR-compatible endpoint)
            path = "/proxy/ts/stream/\(uuid)"
        } else {
            throw PVRClientError.apiError("No stream UUID for channel \(channelId)")
        }
        guard let url = connection.url(path) else { throw PVRClientError.invalidResponse }
        return url
    }

    // MARK: - HLS live output (#193)

    /// Probes once per server whether it has HLS output, and whether this
    /// user may stop HLS sessions. nil when the answer couldn't be read.
    @discardableResult
    func ensureHLSSupportProbed() async -> Bool? {
        if let hlsOutputSupported { return hlsOutputSupported }
        guard config.isConfigured, !config.isDemoMode else { return nil }
        // Streamer-level XC accounts have no REST token to stop a session with.
        if useOutputEndpoints && accessToken == nil {
            hlsOutputSupported = false
            return false
        }
        if let hlsProbe { return await hlsProbe.value }
        let probe = Task { () -> Bool? in
            let answer = try? await self.authenticatedResponse(
                DispatcharrHLS.probeURL(baseURL: self.baseURL), expectedStatusCodes: [403, 404, 405]
            )
            return answer.flatMap { DispatcharrHLS.supportsHLS(probeStatus: $0.1.statusCode) }
        }
        hlsProbe = probe
        let supported = await probe.value
        if hlsProbe == probe {
            hlsProbe = nil
            if let supported {
                hlsOutputSupported = supported
                print("[Dispatcharr] HLS live output \(supported ? "available" : "not available")")
            }
        }
        return supported
    }

    /// Asks for `url` without following the redirect, so the session token
    /// can be read off it, and returns the playlist for the player. Anything
    /// unexpected plays MPEG-TS instead, with a notice saying why.
    private func openHLSSession(at url: URL) async -> URL {
        let mpegtsURL = DispatcharrHLS.applying(format: .mpegts, to: url)
        let result: DispatcharrHLS.OpenResult
        do {
            let response = try await unredirectedStreamResponse(url)
            result = DispatcharrHLS.openResult(
                status: response.statusCode,
                location: response.value(forHTTPHeaderField: "Location"),
                tokenHeader: response.value(forHTTPHeaderField: DispatcharrHLS.sessionTokenHeader)
            )
        } catch {
            noteHLSFallback("HLS couldn't be started (\(error.localizedDescription)). Playing MPEG-TS instead.")
            return mpegtsURL
        }
        switch result {
        case .session(let token, let location):
            guard let playlist = absoluteURL(from: location) else {
                noteHLSFallback("HLS couldn't be started. Playing MPEG-TS instead.")
                return mpegtsURL
            }
            activeHLSToken = token
            activeHLSPlaylist = playlist
            return playlist
        case .redirect(let location):
            return absoluteURL(from: location) ?? mpegtsURL
        case .streaming:
            noteHLSFallback("The server sent MPEG-TS instead of HLS.")
            return mpegtsURL
        case .failed(let status):
            noteHLSFallback("HLS isn't available for this channel right now (HTTP \(status)). Playing MPEG-TS instead.")
            return mpegtsURL
        }
    }

    private func noteHLSFallback(_ notice: String) {
        streamQualityNotice = [streamQualityNotice, notice].compactMap { $0 }.joined(separator: " ")
        connection.log("GET", "/proxy/ts/stream (HLS fallback)", notice, success: false)
    }

    /// The first response to a live stream request, with redirects left
    /// unfollowed and the body never read, after one sign-in retry on 401.
    private func unredirectedStreamResponse(_ url: URL) async throws -> HTTPURLResponse {
        for attempt in 0..<2 {
            if !isAuthenticated {
                try await authenticate()
            }
            var request = URLRequest(url: url)
            request.allHTTPHeaderFields = streamAuthHeaders()
            let (bytes, response) = try await connection.session.bytes(for: request, delegate: RedirectDelegate(follows: false))
            // Stop here: a redirect has nothing to read, and a stream never ends.
            bytes.task.cancel()
            guard let httpResponse = response as? HTTPURLResponse else { throw PVRClientError.invalidResponse }
            guard httpResponse.statusCode == 401, attempt == 0 else { return httpResponse }
            await renewRejectedSession()
        }
        throw PVRClientError.sessionExpired
    }

    func stopLiveStream(openedAt url: URL) async {
        guard url == activeHLSPlaylist else { return }
        await stopLiveStream()
    }

    /// Stops the HLS session the last live URL opened, so the server frees
    /// the connection now rather than when it notices the player stopped
    /// polling. Best-effort; a 404 means it was already gone.
    private func stopLiveStream() async {
        guard let token = activeHLSToken else { return }
        activeHLSToken = nil
        activeHLSPlaylist = nil
        guard let url = DispatcharrHLS.sessionURL(baseURL: baseURL, token: token) else { return }
        _ = try? await authenticatedResponse(url, method: "DELETE", expectedStatusCodes: [404])
    }

    // MARK: - Output Profiles (#161)

    /// Fetches the server's Output Profiles, keeping only active ones, and
    /// caches them. Throws when the endpoint can't be read (older Dispatcharr,
    /// or an account without API access) so callers can distinguish that from
    /// an empty list.
    @discardableResult
    func getOutputProfiles() async throws -> [DispatcharrOutputProfile] {
        guard !config.isDemoMode || config.isMockServer else {
            outputProfiles = []
            return []
        }
        // Streamer-level XC accounts have no REST token to call the API with.
        if useOutputEndpoints && accessToken == nil {
            throw PVRClientError.apiError("Output profiles need API access")
        }
        let all: [DispatcharrOutputProfile] = try await fetchAllPages(connection.url("/api/core/outputprofiles/"))
        let active = all.filter(\.isActive)
        outputProfiles = active
        return active
    }

    /// Ensures the profile cache is populated, fetching if needed. Failures are
    /// swallowed: the picker then shows only Original, and playback falls back.
    func ensureOutputProfilesLoaded() async {
        guard outputProfiles == nil else { return }
        _ = try? await getOutputProfiles()
    }

    /// Matches the saved choice against the server's active profiles,
    /// refreshing the cache when the saved id isn't in it (a profile created
    /// since the last fetch should work without a relaunch).
    private func resolveOutputProfile(selectedId: Int?) async -> DispatcharrOutputProfile.Resolution {
        guard let selectedId else { return .original }
        if outputProfiles?.contains(where: { $0.id == selectedId }) != true {
            _ = try? await getOutputProfiles()
        }
        return DispatcharrOutputProfile.resolve(selectedId: selectedId, available: outputProfiles)
    }
}
