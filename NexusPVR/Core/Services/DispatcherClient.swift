//
//  DispatcherClient.swift
//  DispatcherPVR
//
//  Dispatcharr REST API client with JWT authentication
//

import Foundation
import Combine

@MainActor
final class DispatcherClient: ObservableObject, ConnectedPVRClient, VODProviding, DispatcharrAppDataTransport {
    @Published var isAuthenticated = false
    @Published var isConnecting = false

    let connection: PVRConnection
    var accessToken: String? {
        didSet {
            guard accessToken != oldValue else { return }
            // Streams already playing pick up the new token on their next request.
            StreamHeaderOverride.setAuthorization(accessToken.map { "Bearer \($0)" })
            scheduleTokenRenewal()
        }
    }
    var refreshToken: String?
    var tokenRenewalTask: Task<Void, Never>?
    /// When true, use `X-API-Key` header instead of `Bearer` JWT
    var useApiKeyAuth = false
    /// When true, use output/XC endpoints instead of REST API (for Streamer users)
    var useOutputEndpoints = false
    /// Whether the server honours `start`/`end` on `/api/epg/grid/` (#157).
    /// nil until probed: an older server ignores the parameters and answers
    /// its fixed 25h window, so support can't be assumed.
    var gridWindowSupport: Bool?
    var gridWindowProbe: Task<Data?, Error>?
    /// Whether the server has native HLS live output that this user can stop
    /// (#193). nil until probed; Settings only offers the format when true.
    @Published var hlsOutputSupported: Bool?
    /// What Dispatcharr would pick for this user (their Output Format
    /// override, else the server default), for the Server default choice
    /// (#204). nil until read; read once per session and again whenever
    /// Settings opens.
    @Published var serverOutputFormat: LiveStreamFormat?
    var hlsProbe: Task<Bool?, Never>?
    /// Token of the HLS session the last live URL opened, stopped when
    /// playback ends or another channel opens.
    var activeHLSToken: String?
    /// The playlist the player was given for that session — see
    /// `stopLiveStream(openedAt:)`.
    var activeHLSPlaylist: URL?
    /// Copy of the playback positions in the user's app data on the server
    /// (#199), on servers that have the endpoint.
    private(set) lazy var positionSync: DispatcharrPositionSync = {
        let sync = DispatcharrPositionSync(transport: self)
        sync.onSupportChange = { [weak self, unowned sync] _ in
            self?.syncsPositionsViaServer = sync.syncsWithServer
        }
        return sync
    }()
    /// Mirrors `positionSync.syncsWithServer` for Settings (#199).
    @Published var syncsPositionsViaServer = false
    var authInProgress: Task<Void, Error>?
    /// Set when the token endpoint answered 429: no sign-in is attempted
    /// before this time, so retries don't keep the server's limit tripped.
    var signInNotBefore: Date?
    /// Which channel ids, logos and stream UUIDs belong together.
    var channelIndex = DispatcharrChannelIndex()
    /// Direct logo URLs from M3U/XC parsing, keyed by channel ID
    var channelLogoURLs: [Int: String] = [:]
    /// Channel groups extracted from M3U group-title or XC categories
    var outputChannelGroups: [ChannelGroup] = []
    /// In-memory map of synthetic recurring IDs -> Dispatcharr series rule, used for cancel.
    var seriesRuleIndex: [Int: DispatcharrSeriesRule] = [:]
    /// In-memory map of recording id -> playback URL path from Dispatcharr custom_properties.file_url.
    var recordingIdToPlaybackPath: [Int: String] = [:]
    /// Cache of M3U profile id -> profile name, populated by `getM3UAccounts()`.
    /// Dispatcharr 0.24.0 stopped sending `m3u_profile_name` in /proxy/ts/status,
    /// so we resolve names client-side from the M3U accounts endpoint.
    var m3uProfileNameCache: [Int: String] = [:]
    /// Active Output Profiles reported by `/api/core/outputprofiles/` (#161).
    /// Nil until a fetch succeeds, so "the endpoint isn't available" can be
    /// told apart from "the server has no profiles". Published so the Settings
    /// picker refreshes when the list arrives.
    @Published var outputProfiles: [DispatcharrOutputProfile]?
    /// Set when the last `liveStreamURL(channelId:)` could not honour the
    /// user's chosen output profile and fell back to the original stream. The
    /// player shows it once (see `PVRClientProtocol`); nil when nothing to say.
    @Published var streamQualityNotice: String?

    init(config: ServerConfig? = nil,
         networkEventLogger: some NetworkEventLogging = Dependencies.networkEventLog,
         networkPath: any NetworkPathReporting = Dependencies.networkPathReporter) {
        connection = PVRConnection(config: config, eventLogger: networkEventLogger, networkPath: networkPath)
    }

    func updateConfig(_ newConfig: ServerConfig) {
        connection.config = newConfig
        accessToken = nil
        refreshToken = nil
        signInNotBefore = nil
        useApiKeyAuth = false
        useOutputEndpoints = false
        gridWindowSupport = nil
        gridWindowProbe?.cancel()
        gridWindowProbe = nil
        hlsOutputSupported = nil
        serverOutputFormat = nil
        hlsProbe?.cancel()
        hlsProbe = nil
        activeHLSToken = nil
        activeHLSPlaylist = nil
        positionSync.reset()
        channelIndex = DispatcharrChannelIndex(logoIds: channelIndex.logoIds)
        outputProfiles = nil
        streamQualityNotice = nil
        isAuthenticated = false
    }

    /// Whether this account signs in with an Xtream Codes login rather than an API key.
    var hasXCCredentials: Bool {
        !config.password.isEmpty && !config.username.isEmpty && config.apiKey.isEmpty
    }

    func clearStreamQualityNotice() {
        streamQualityNotice = nil
    }
}
