//
//  AppState.swift
//  nextpvr-apple-client
//
//  Global application state
//

import Foundation
import SwiftUI
import Combine

@MainActor
final class AppState: ObservableObject {
    let isUITesting: Bool = ProcessInfo.processInfo.arguments.contains("--ui-testing")

    /// Test-only override for the initial landing tab. When set, this takes
    /// precedence over any persisted `UserPreferences` so tests can be
    /// deterministic regardless of what's stored on disk or in the iCloud
    /// KV store. Always nil in production. Mirrors the
    /// `UserPreferences.demoStore` pattern already used in the codebase.
    nonisolated(unsafe) static var testLandingTabOverride: LandingTabOption?

    @Published var selectedTab: Tab = AppState.initialLandingTab()
    @Published var searchQuery: String = ""
    @Published var guideChannelFilter: String = ""
    @Published var guideGroupFilter: Int? = nil
    @Published var guideProfileFilter: Int? = nil
    @Published var isShowingPlayer = false

    #if os(iOS)
    /// Whether the floating bottom bar should be hidden (e.g. while scrolling down in the guide)
    @Published var isBottomBarHidden = false
    #endif

    // Topic picker state (shared between TopicsView and iOS nav bar)
    @Published var topicKeywords: [String] = []
    @Published var topicKeywordMatchCounts: [String: Int] = [:]
    @Published var selectedTopicKeyword: String = ""
    /// Set to open macOS Settings on a given category (e.g. Topics from the
    /// sidebar's "Manage"); Settings applies it and clears it.
    @Published var requestedSettingsCategory: SettingsCategory?
    @Published var showingCalendar = false
    /// Persists the calendar's visible day while macOS temporarily replaces
    /// navigation with PlayerView during catch-up playback.
    @Published var calendarSelectedDate = Date()
    /// Calendar filter: only programs scheduled to be recorded.
    @Published var calendarShowsScheduledOnly = false

    // Recordings filter state (shared between RecordingsListView and iOS nav bar)
    @Published var recordingsFilter: RecordingsFilter = .completed
    @Published var recordingsFilterUserOverride = false
    @Published var activeRecordingCount = 0
    @Published var recordingsSeriesItems: [RecordingsSeriesItem] = []
    @Published var recordingsSeriesIsLoading = false
    @Published var selectedRecordingsSeriesName: String = ""
    @Published var showingRecordingsSeriesList = false
    var recordingsHasActive: Bool { activeRecordingCount > 0 }
    var hasSelectedRecordingsSeries: Bool { !selectedRecordingsSeriesName.isEmpty }
    /// The playback `currentlyPlaying…` describes, in the player or in picture
    /// in picture; nil when nothing plays. A change of id is what makes the
    /// navigation views build a new player.
    @Published private(set) var currentlyPlayingID: PlaybackID?
    /// How many times something was played from its beginning on purpose — see
    /// `PlaybackID.restarts`.
    private var playbackRestarts = 0
    @Published var currentlyPlayingURL: URL?
    @Published var currentlyPlayingTitle: String?
    @Published var currentlyPlayingRecordingId: Int?
    /// Set when the player is showing a local downloaded file, so its position
    /// is saved to that item's sidecar rather than to the server.
    @Published var currentlyPlayingDownloadId: UUID?
    @Published var currentlyPlayingResumePosition: Int?
    @Published var currentlyPlayingChannelId: Int?
    @Published var currentlyPlayingChannelName: String?
    @Published var currentlyPlayingIsRecordingInProgress = false
    @Published var currentlyPlayingRecordingStartTime: Date?
    /// Dispatcharr catch-up (timeshift) session id (#119), when the current
    /// stream is archived playback rather than live/recording. Revoked by
    /// `PlayerView` on teardown — see `endCatchupSessionIfNeeded()`.
    @Published var currentlyPlayingCatchupSessionId: String?
    /// The programme the current catch-up session was minted for (#150), so the
    /// player can mint the next session in the chain when the archive runs out
    /// while the programme is still airing.
    @Published var currentlyPlayingCatchupProgram: CatchupProgramContext?
    /// The uuid of the VOD movie or episode being played (#17); nil for
    /// everything else. Its position is saved on the device by `PlayerView`.
    @Published var currentlyPlayingVODId: String?
    /// Guide time that launched the current catch-up playback. Unlike the
    /// session id, this intentionally survives `stopPlayback()` long enough
    /// for a reconstructed macOS guide to consume and restore it.
    private(set) var catchupGuideReturnTime: Date?

    // Navigation state
    @Published var selectedChannel: Channel?
    @Published var selectedProgram: Program?
    @Published var selectedRecording: Recording?
    #if DISPATCHERPVR
    /// Channel whose archive browser is opened from the Channels page.
    /// Global navigation state lets macOS restore the destination after PlayerView
    /// temporarily replaces the entire navigation hierarchy.
    @Published var selectedCatchupChannel: Channel?
    #endif
    #if os(tvOS)
    /// When true, the global tvOS escape handler must not move focus to the sidebar.
    @Published var tvosBlocksSidebarExitCommand = false
    /// Settings-specific exit orchestration for tvOS.
    @Published var tvosSettingsHasPopup = false
    @Published var tvosSettingsShowingEventLog = false
    @Published var tvosSettingsDismissPopupRequest = 0
    @Published var tvosSettingsDismissEventLogRequest = 0
    /// A Settings category page is open (Back returns to the index).
    @Published var tvosSettingsShowingCategory = false
    @Published var tvosSettingsCloseCategoryRequest = 0
    @Published var tvosPlayerSettingsPanelOpen = false
    /// Incremented when the sidebar hands focus to the Channels page so the
    /// grid always starts on the first channel card (#111).
    @Published var tvosChannelsFocusFirstRequest = 0
    #endif

    // Alert state
    @Published var alertMessage: String?
    @Published var isShowingAlert = false

    /// True while a stream URL is being resolved, before the player can open.
    /// For NextPVR live TV this covers starting the server-side timeshift buffer
    /// and waiting for it to fill, which takes a few seconds — long enough that
    /// without feedback it looks like the tap did nothing.
    @Published var isPreparingStream = false

    #if !os(tvOS)
    /// Queued + running offline downloads, mirrored from `DownloadManager` for
    /// the sidebar badge. Kept here rather than read from the manager directly
    /// so a download's twice-a-second progress tick doesn't re-render the whole
    /// navigation tree — this only changes when the count does.
    @Published var activeDownloadCount = 0
    #endif

    #if DISPATCHERPVR
    // Active stream count for badge
    @Published var activeStreamCount = 0
    // M3U account error indicator for badge
    @Published var hasM3UErrors = false
    /// User role level from Dispatcharr (0=Streamer, 1=Standard, 10=Admin)
    @Published var userLevel: Int = 10 {
        didSet { reconcileSelectedTabForCurrentAccess() }
    }

    // On Demand (#17)
    /// How many movies and series the server offers; `.none` until asked, and
    /// for servers without VOD. Drives whether the On Demand menu shows.
    @Published var vodCounts: VODCounts = .none
    /// Which half of the library the On Demand page lists.
    @Published var vodKind: VODKind = AppState.initialVODKind()
    /// The movie or series whose page is open; nil shows the poster index.
    @Published var selectedVODItem: VODItem?
    var showsVOD: Bool { !vodCounts.isEmpty }

    /// Most recent `EnvironmentSettings` payload from
    /// `GET /api/core/settings/env/`. Nil until the first poll completes, or
    /// when running in demo / output-only mode (where the endpoint is not
    /// reachable). When nil and `environmentAvailable` is false, the UI
    /// shows "not available on this server version"; when nil and
    /// `environmentAvailable` is true, the UI shows a "loading" placeholder.
    /// (#112)
    @Published var environmentSettings: EnvironmentSettings?
    #else
    /// NexusPVR users always have full access
    var userLevel: Int { 10 }
    /// On Demand is a Dispatcharr feature.
    var showsVOD: Bool { false }
    #endif

    /// Whether the user chose to hide all recording features in Settings (#110).
    @Published var hideRecordings: Bool = UserPreferences.load().hideRecordings {
        didSet { reconcileSelectedTabForCurrentAccess() }
    }

    /// The appearance the user chose in Settings (#108). Applied at the root
    /// of the scene so a change takes effect immediately, without a relaunch.
    @Published var theme: AppTheme = UserPreferences.load().theme

    #if os(tvOS)
    /// The tvOS UI font size the user chose in Settings (#107).
    ///
    /// The value that fonts and metrics actually read is the
    /// `Theme.uiFontSize` global — `Font` extensions are static, so they
    /// can't observe an environment object. This published mirror exists
    /// to *invalidate* the view tree: every view holding `appState` as an
    /// `@EnvironmentObject` re-evaluates its body when this changes, and
    /// picks up the new global on the way through. That applies the new
    /// size live without an `.id()` bump at the root, which would reset
    /// navigation and bounce the user out of Settings mid-change.
    @Published var uiFontSize: UIFontSize = UserPreferences.load().uiFontSize {
        didSet { Theme.uiFontSize = uiFontSize }
    }

    /// Columns in the tvOS Channels grid (#177); nil = Auto.
    @Published var channelsPerRow: Int? = ChannelGridLayout.columns(UserPreferences.load().channelsPerRow)
    #endif

    /// Whether recording-related UI (tabs, menus, buttons) should be shown.
    var showsRecordings: Bool { userLevel >= 1 && !hideRecordings }

    #if DISPATCHERPVR
    /// Whether the current user can create/modify/delete recordings
    var canManageRecordings: Bool { userLevel >= 10 && !hideRecordings }
    #else
    /// Whether the current user can create/modify/delete recordings
    var canManageRecordings: Bool { !hideRecordings }
    #endif

    #if DISPATCHERPVR
    private var streamCountTask: Task<Void, Never>?

    func startStreamCountPolling(client: DispatcherClient) {
        stopStreamCountPolling()
        // Streamer users (output-only) have no access to proxy/m3u APIs
        guard !client.useOutputEndpoints else { return }
        streamCountTask = Task { [weak self] in
            while !Task.isCancelled {
                // Skip polling while player is active to reduce network/CPU during playback
                if self?.isShowingPlayer != true {
                    do {
                        let status = try await client.getProxyStatus()
                        let newCount = status.count ?? status.channels?.count ?? 0
                        // Assigning an unchanged value still re-renders
                        // every view observing AppState.
                        if self?.activeStreamCount != newCount {
                            self?.activeStreamCount = newCount
                        }
                    } catch {
                        // Silently ignore - badge just won't update
                    }
                    do {
                        let accounts = try await client.getM3UAccounts()
                        let activeAccounts = accounts.filter { $0.isActive && !$0.locked }
                        let hasErrors = activeAccounts.contains { $0.status != "success" }
                        if self?.hasM3UErrors != hasErrors {
                            self?.hasM3UErrors = hasErrors
                        }
                    } catch {
                        // Silently ignore
                    }
                }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func stopStreamCountPolling() {
        streamCountTask?.cancel()
        streamCountTask = nil
    }

    /// Whether the `EnvironmentSettings` endpoint is reachable for this
    /// client. Used by the Settings UI to decide between "loading…",
    /// "not available on this server version", and the populated IP/
    /// country panel. (#112)
    var environmentAvailable: Bool {
        guard let envClient = _lastEnvClient else { return false }
        return !envClient.useOutputEndpoints
            && (!envClient.config.isDemoMode || envClient.config.isMockServer)
    }
    /// Holds the most recent client used to fetch environment settings.
    /// Tracked so `environmentAvailable` can answer without callers
    /// needing to thread the client through. (#112)
    private var _lastEnvClient: DispatcherClient?

    private var environmentSettingsTask: Task<Void, Never>?

    /// Steady-state cadence for the environment endpoint. The data changes
    /// rarely (only on Dispatcharr restart), so 30 s is plenty. (#112)
    static let environmentRefreshInterval: Duration = .seconds(30)

    /// Faster catch-up delays used while the server reports the IP lookup as
    /// still pending. Dispatcharr never resolves the public IP at startup: the
    /// first `GET /api/core/settings/env/` returns `ip_lookup_pending: true`
    /// and kicks off a background thread (ipify + geo lookup) that usually
    /// finishes within a couple of seconds. Polling at the steady 30 s cadence
    /// meant the UI sat on "Looking up…" long after the server had the answer,
    /// so back off gently instead — these five retries cover the first ~30 s
    /// before falling back to `environmentRefreshInterval`. (#112)
    static let environmentPendingRetryDelays: [Duration] = [
        .seconds(2), .seconds(3), .seconds(5), .seconds(8), .seconds(12)
    ]

    /// Whether the payload means "the server is still working on it", i.e. the
    /// UI is showing a placeholder and a quick re-poll is worthwhile. A nil
    /// `publicIP` counts even without the pending flag, since an older
    /// Dispatcharr may omit it while the background lookup runs.
    static func isEnvironmentLookupPending(_ env: EnvironmentSettings) -> Bool {
        guard env.ipLookupEnabled else { return false }
        return env.ipLookupPending || env.publicIP == nil
    }

    /// Refresh the server environment settings, polling quickly while the
    /// server reports the lookup as pending and settling to
    /// `environmentRefreshInterval` once it resolves. Cancels any in-flight
    /// refresh task first. (#112)
    func startEnvironmentSettingsRefresh(client: DispatcherClient) {
        stopEnvironmentSettingsRefresh()
        _lastEnvClient = client
        // Output-only deployments don't have the env endpoint. Built-in demo
        // mode is offline, but the local mock fixture exposes the endpoint.
        guard !client.useOutputEndpoints,
              !client.config.isDemoMode || client.config.isMockServer else {
            environmentSettings = nil
            return
        }
        environmentSettingsTask = Task { [weak self] in
            var pendingRetry = 0
            while !Task.isCancelled {
                var delay = Self.environmentRefreshInterval
                // Skip during playback to reduce network chatter.
                if self?.isShowingPlayer != true {
                    do {
                        let result = try await client.getEnvironmentSettings()
                        self?.environmentSettings = result
                        if let result, Self.isEnvironmentLookupPending(result),
                           pendingRetry < Self.environmentPendingRetryDelays.count {
                            delay = Self.environmentPendingRetryDelays[pendingRetry]
                            pendingRetry += 1
                        } else {
                            pendingRetry = 0
                        }
                    } catch {
                        // Silently ignore — the UI keeps showing the last
                        // good value. Nil is treated as "still loading" if
                        // the endpoint is reachable.
                    }
                }
                try? await Task.sleep(for: delay)
            }
        }
    }

    func stopEnvironmentSettingsRefresh() {
        environmentSettingsTask?.cancel()
        environmentSettingsTask = nil
    }
    #endif

    #if DISPATCHERPVR
    // MARK: - On Demand (#17)

    /// Opens the Movies or Series index, closing any open title.
    func showVOD(_ kind: VODKind) {
        vodKind = kind
        selectedVODItem = nil
    }

    /// Asks the server what it has on demand. A failure keeps the last known
    /// counts, so a network blip doesn't make the menu flicker away.
    func refreshVODAvailability(client: any VODProviding) async {
        guard let counts = try? await client.getVODCounts() else { return }
        applyVODCounts(counts)
    }

    func applyVODCounts(_ counts: VODCounts) {
        vodCounts = counts
        if counts.count(for: vodKind) == 0, let available = counts.availableKinds.first {
            vodKind = available
        }
        if counts.isEmpty {
            selectedVODItem = nil
            if selectedTab == .vod { selectedTab = .guide }
        }
    }
    #endif

    #if !TOPSHELF_EXTENSION
    private var recordingsActivityTask: Task<Void, Never>?

    func startRecordingsActivityPolling(client: PVRClient) {
        stopRecordingsActivityPolling()
        recordingsActivityTask = Task { [weak self] in
            while !Task.isCancelled {
                // Skip polling while player is active to reduce network/CPU during playback
                if self?.isShowingPlayer != true {
                    await self?.refreshRecordingsActivity(client: client)
                }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func stopRecordingsActivityPolling() {
        recordingsActivityTask?.cancel()
        recordingsActivityTask = nil
    }

    func refreshRecordingsActivity(client: PVRClient) async {
        if !client.isConfigured {
            activeRecordingCount = 0
            return
        }
        do {
            if !client.isAuthenticated {
                try await client.authenticate()
            }
            let (_, recording, _) = try await client.getAllRecordings()
            if activeRecordingCount != recording.count {
                activeRecordingCount = recording.count
            }
        } catch {
            // Silently ignore transient errors; keep last known badge state.
        }
    }

    func refreshRecordingsSidebarData(client: PVRClient) async {
        if !client.isConfigured {
            activeRecordingCount = 0
            recordingsSeriesItems = []
            recordingsSeriesIsLoading = false
            return
        }

        recordingsSeriesIsLoading = true
        defer { recordingsSeriesIsLoading = false }

        do {
            if !client.isAuthenticated {
                try await client.authenticate()
            }
            let (completed, recording, scheduled) = try await client.getAllRecordings()
            activeRecordingCount = recording.count

            let grouped = Dictionary(grouping: (completed + recording + scheduled).filter { $0.seriesInfo != nil }) {
                $0.seriesInfo!.seriesName
            }
            recordingsSeriesItems = grouped
                .map { name, recordings in
                    RecordingsSeriesItem(name: name, count: recordings.count)
                }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        } catch {
            // Keep previous values on transient failures.
        }
    }
    #endif

    func showAlert(_ message: String) {
        alertMessage = message
        isShowingAlert = true
    }

    init() {
        applyDemoPageArguments()
    }

    /// Opens a sub-page at launch, for screenshots and UI tests. Demo mode
    /// only; see also `--demo-tab` in `initialLandingTab()`.
    ///
    /// - `--demo-recordings Scheduled | Series | <series name>`
    /// - `--demo-vod Movies | Series | <title>` (Dispatcharr)
    /// - `--demo-settings <category title>`, e.g. `Topics`
    private func applyDemoPageArguments() {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--demo-mode") else { return }
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag),
                  arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        if let recordings = value(after: "--demo-recordings") {
            if recordings == "Series" {
                showRecordingsSeriesMenu(userInitiated: true)
            } else if let filter = RecordingsFilter(rawValue: recordings) {
                setRecordingsFilter(filter, userInitiated: true)
            } else {
                selectRecordingsSeries(named: recordings, userInitiated: true)
            }
        }
        #if DISPATCHERPVR
        if let vod = value(after: "--demo-vod") {
            if let kind = VODKind(rawValue: vod) {
                showVOD(kind)
            } else if let title = DemoVODLibrary.item(named: vod) {
                vodKind = title.kind
                selectedVODItem = title
            }
        }
        #endif
        if let title = value(after: "--demo-settings"),
           let category = SettingsCategory.allCases.first(where: { $0.title == title }) {
            requestedSettingsCategory = category
        }
    }

    func setRecordingsFilter(_ filter: RecordingsFilter, userInitiated: Bool) {
        recordingsFilter = filter
        selectedRecordingsSeriesName = ""
        showingRecordingsSeriesList = false
        if userInitiated {
            recordingsFilterUserOverride = true
        }
    }

    // MARK: - Landing Tab

    /// Resolve the initial landing tab. Honors `testLandingTabOverride` if
    /// set (used by tests for deterministic behavior), otherwise falls back
    /// to the persisted `UserPreferences` value. Unknown / future raw
    /// values fall back to `.guide` so the app still launches cleanly
    /// after a downgrade or corrupted preference blob.
    static func initialLandingTab() -> Tab {
        if let override = testLandingTabOverride {
            return tab(for: override)
        }
        // `--demo-mode --demo-tab Settings` opens any page, for screenshots
        // and UI tests (values are Tab raw values). Demo mode only.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--demo-mode"),
           let index = arguments.firstIndex(of: "--demo-tab"),
           arguments.indices.contains(index + 1),
           let tab = Tab(rawValue: arguments[index + 1]) {
            return tab
        }
        let prefs = UserPreferences.load()
        if prefs.hideRecordings && prefs.landingTab == .completedRecordings {
            return .guide
        }
        #if os(tvOS) && DISPATCHERPVR
        // Status may be the landing page synced from another device; tvOS
        // has no Status page for now.
        if prefs.landingTab == .stats {
            return .guide
        }
        #endif
        return tab(for: prefs.landingTab)
    }

    #if DISPATCHERPVR
    /// The half of the On Demand library a landing option opens; nil for
    /// every other landing (#192).
    static func vodKind(for option: LandingTabOption) -> VODKind? {
        switch option {
        case .vodMovies: return .movies
        case .vodSeries: return .series
        default: return nil
        }
    }

    /// The On Demand index to start on: the landing page's when it is one,
    /// Movies otherwise. The counts aren't known yet at launch, so
    /// `applyVODCounts` corrects this once the server has answered.
    static func initialVODKind() -> VODKind {
        let option = testLandingTabOverride ?? UserPreferences.load().landingTab
        return vodKind(for: option) ?? .movies
    }
    #endif

    /// Map a `LandingTabOption` to the corresponding `Tab`.
    /// The mapping is one-way and centralized so that preferences can be
    /// applied consistently across all platforms and launch paths.
    static func tab(for option: LandingTabOption) -> Tab {
        switch option {
        case .guide: return .guide
        case .channels: return .channels
        case .completedRecordings: return .recordings
        #if DISPATCHERPVR
        case .stats: return .stats
        case .vodMovies, .vodSeries: return .vod
        #endif
        }
    }

    /// Whether a landing option's target tab is available to the current
    /// user. The Completed Recordings landing requires `userLevel >= 1`
    /// (recordings access) and the Status landing (Dispatcharr only)
    /// requires `userLevel >= 1`; an On Demand landing requires the server
    /// to have titles of that kind (`vodCounts`); the other landings are
    /// always available.
    /// Used by both the Settings picker (to filter out unavailable
    /// options) and `applyLandingTab` (to redirect to Guide if needed).
    static func isLandingOptionAvailable(
        _ option: LandingTabOption,
        forUserLevel userLevel: Int,
        hideRecordings: Bool = false,
        vodCounts: VODCounts = .none
    ) -> Bool {
        switch option {
        case .guide, .channels:
            return true
        case .completedRecordings:
            return userLevel >= 1 && !hideRecordings
        #if DISPATCHERPVR
        case .stats:
            // tvOS has no Status page for now.
            #if os(tvOS)
            return false
            #else
            return userLevel >= 1
            #endif
        case .vodMovies:
            return vodCounts.movies > 0
        case .vodSeries:
            return vodCounts.series > 0
        #endif
        }
    }

    /// Keep the selected tab in sync with the user's current access level.
    /// Dispatcharr resolves `userLevel` after launch, so a persisted landing
    /// tab can briefly select Recordings before the app learns the current
    /// user is a Streamer. Redirect in that case so the UI never stays on a
    /// tab that the sidebars have hidden.
    func reconcileSelectedTabForCurrentAccess() {
        if selectedTab == .recordings && !showsRecordings {
            selectedTab = .guide
        }
        #if DISPATCHERPVR
        #if os(tvOS)
        if selectedTab == .stats {
            selectedTab = .guide
        }
        #else
        if selectedTab == .stats && userLevel < 1 {
            selectedTab = .guide
        }
        #endif
        #endif
    }

    /// Convenience helper used by settings UI when applying a new landing
    /// preference: navigates to the right tab and, for `.completedRecordings`,
    /// forces the completed filter without setting the user-override flag.
    /// If the requested option is not available for the current user
    /// (e.g. Completed Recordings for a Dispatcharr streamer without
    /// recordings access), falls back to the Guide tab so the user never
    /// lands on a hidden/non-existent destination.
    func applyLandingTab(_ option: LandingTabOption) {
        let resolved: LandingTabOption
        #if DISPATCHERPVR
        let counts = vodCounts
        #else
        let counts = VODCounts.none
        #endif
        if Self.isLandingOptionAvailable(option, forUserLevel: userLevel, hideRecordings: hideRecordings, vodCounts: counts) {
            resolved = option
        } else {
            resolved = .guide
        }
        let target = Self.tab(for: resolved)
        selectedTab = target
        #if DISPATCHERPVR
        if let kind = Self.vodKind(for: resolved) {
            showVOD(kind)
        }
        #endif
        if resolved == .completedRecordings {
            recordingsFilter = .completed
            selectedRecordingsSeriesName = ""
            showingRecordingsSeriesList = false
            // The user explicitly chose this landing — do not mark as override.
            recordingsFilterUserOverride = false
        }
    }

    func selectRecordingsSeries(named seriesName: String, userInitiated: Bool) {
        selectedRecordingsSeriesName = seriesName
        showingRecordingsSeriesList = false
        if userInitiated {
            recordingsFilterUserOverride = true
        }
    }

    func showRecordingsSeriesMenu(userInitiated: Bool) {
        selectedRecordingsSeriesName = ""
        showingRecordingsSeriesList = true
        if userInitiated {
            recordingsFilterUserOverride = true
        }
    }

    /// Runs stream-URL resolution behind the "starting stream" indicator. Clears
    /// the indicator however the work ends, so a thrown error can't leave it stuck.
    func preparingStream<T>(_ work: () async throws -> T) async rethrows -> T {
        isPreparingStream = true
        defer { isPreparingStream = false }
        return try await work()
    }

    /// Shows the player on `url`. What was playing ends, unless it is the same
    /// thing (`PlaybackID`): that one goes on where it is, back from picture in
    /// picture if it was there. `fromBeginning` starts it over instead.
    func playStream(
        url: URL,
        title: String,
        downloadId: UUID? = nil,
        recordingId: Int? = nil,
        resumePosition: Int? = nil,
        channelId: Int? = nil,
        channelName: String? = nil,
        isRecordingInProgress: Bool = false,
        recordingStartTime: Date? = nil,
        catchupSessionId: String? = nil,
        catchupProgram: CatchupProgramContext? = nil,
        catchupGuideReturnTime: Date? = nil,
        vodId: String? = nil,
        fromBeginning: Bool = false
    ) {
        #if DEBUG
        let effectiveURL: URL
        if UserDefaults.standard.bool(forKey: "debugStreamEnabled"),
           let debugURL = UserDefaults.standard.string(forKey: "debugStreamURL"),
           let override = URL(string: debugURL) {
            effectiveURL = override
            print("DEBUG: stream URL overridden to \(debugURL)")
        } else {
            effectiveURL = url
        }
        #else
        let effectiveURL = url
        #endif
        if fromBeginning { playbackRestarts += 1 }
        currentlyPlayingID = PlaybackID(
            PlaybackContent(
                downloadId: downloadId,
                vodId: vodId,
                recordingId: recordingId,
                catchupProgram: catchupProgram,
                channelId: channelId
            ),
            openedAt: effectiveURL,
            restarts: playbackRestarts
        )
        currentlyPlayingURL = effectiveURL
        // Callers pass raw EPG titles; drop the ᴺᵉʷ / ᴸᶦᵛᵉ markers for display.
        currentlyPlayingTitle = EPGTitleMarkers.clean(title)
        currentlyPlayingDownloadId = downloadId
        currentlyPlayingRecordingId = recordingId
        currentlyPlayingResumePosition = resumePosition
        currentlyPlayingChannelId = channelId
        currentlyPlayingChannelName = channelName
        currentlyPlayingIsRecordingInProgress = isRecordingInProgress
        currentlyPlayingRecordingStartTime = recordingStartTime
        currentlyPlayingCatchupSessionId = catchupSessionId
        currentlyPlayingCatchupProgram = catchupProgram
        self.catchupGuideReturnTime = catchupGuideReturnTime
        currentlyPlayingVODId = vodId
        isPreparingStream = false
        isShowingPlayer = true
    }

    func playStream(url: URL, title: String, channelId: Int, channelName: String) {
        var history = WatchHistory.load()
        history.recordChannelPlay(channelId: channelId, channelName: channelName)
        history.save()
        playStream(
            url: url,
            title: title,
            recordingId: nil,
            resumePosition: nil,
            channelId: channelId,
            channelName: channelName
        )
    }

    func stopPlayback() {
        isShowingPlayer = false
        currentlyPlayingID = nil
        currentlyPlayingURL = nil
        currentlyPlayingTitle = nil
        currentlyPlayingDownloadId = nil
        currentlyPlayingRecordingId = nil
        currentlyPlayingResumePosition = nil
        currentlyPlayingChannelId = nil
        currentlyPlayingChannelName = nil
        currentlyPlayingIsRecordingInProgress = false
        currentlyPlayingRecordingStartTime = nil
        currentlyPlayingCatchupSessionId = nil
        currentlyPlayingCatchupProgram = nil
        currentlyPlayingVODId = nil
    }

    /// Clears the pending target only after the reconstructed macOS guide has
    /// had time to install its scroll anchors and restore the horizontal
    /// position. The match prevents an old restoration task from clearing a
    /// newer playback target.
    func clearCatchupGuideReturnTime(ifMatching returnTime: Date) {
        guard catchupGuideReturnTime == returnTime else { return }
        catchupGuideReturnTime = nil
    }

    /// Dismiss the player UI without clearing playback state (used for PiP).
    func dismissPlayer() {
        isShowingPlayer = false
    }
}
