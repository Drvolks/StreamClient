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
final class AppState: ObservableObject, ActionRunner {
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
    @Published var topicKeywords: [String] = [] {
        didSet {
            if !topicKeywords.contains(selectedTopicKeyword) { selectedTopicKeyword = topicKeywords.first ?? "" }
        }
    }
    @Published var topicKeywordMatchCounts: [String: Int] = [:]
    @Published var selectedTopicKeyword: String = ""
    @Published var settings = SettingsNavigation()
    /// Persists the calendar's visible day while macOS temporarily replaces
    /// navigation with PlayerView during catch-up playback.
    @Published var calendarSelectedDate = Date()
    /// Calendar filter: only programs scheduled to be recorded.
    @Published var calendarShowsScheduledOnly = false

    // Recordings filter state (shared between RecordingsListView and iOS nav bar)
    @Published var recordingsFilter: RecordingsFilter = .completed
    @Published var recordingsFilterUserOverride = false
    @Published var activeRecordingCount = 0
    @Published var selectedRecordingsSeriesName: String = ""
    @Published var showingRecordingsSeriesList = false
    var recordingsHasActive: Bool { activeRecordingCount > 0 }
    var hasSelectedRecordingsSeries: Bool { !selectedRecordingsSeriesName.isEmpty }
    /// What the player shows, or picture in picture; nil when nothing plays.
    /// A change of its id is what makes the navigation views build a new player.
    @Published var nowPlaying: NowPlaying?
    /// How many times something was played from its beginning on purpose — see
    /// `PlaybackID.restarts`.
    var playbackRestarts = 0
    /// Guide time that launched the current catch-up playback. Unlike the
    /// session id, this intentionally survives `stopPlayback()` long enough
    /// for a reconstructed macOS guide to consume and restore it.
    var catchupGuideReturnTime: Date?

    // Navigation state
    @Published var selectedRecording: Recording?
    #if DISPATCHERPVR
    /// Channel whose archive browser is opened from the Channels page.
    /// Global navigation state lets macOS restore the destination after PlayerView
    /// temporarily replaces the entire navigation hierarchy.
    @Published var selectedCatchupChannel: Channel?
    #endif
    #if os(tvOS)
    @Published var tvosPlayerSettingsPanelOpen = false
    /// Incremented when the sidebar hands focus to the Channels page so the
    /// grid always starts on the first channel card (#111).
    @Published var tvosChannelsFocusFirstRequest = 0
    #endif

    @Published var actionError: String?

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

    /// Sidebar badges of the Status page (Dispatcharr).
    @Published var activeStreamCount = 0
    @Published var hasM3UErrors = false

    #if DISPATCHERPVR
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

    // Background refreshes — see AppState+Polling.swift
    var recordingsActivityTask: Task<Void, Never>?
    #if DISPATCHERPVR
    var streamCountTask: Task<Void, Never>?
    var environmentSettingsTask: Task<Void, Never>?
    /// The most recent client used to fetch environment settings, so
    /// `environmentAvailable` can answer without one being passed in. (#112)
    var environmentClient: DispatcherClient?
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

    init() {
        applyDemoPageArguments()
    }

    func setRecordingsFilter(_ filter: RecordingsFilter, userInitiated: Bool) {
        recordingsFilter = filter
        selectedRecordingsSeriesName = ""
        showingRecordingsSeriesList = false
        if userInitiated {
            recordingsFilterUserOverride = true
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

    /// Narrows the guide and channels pages to one group, profile or search;
    /// with nothing given, shows every channel.
    func filterGuide(group: Int? = nil, profile: Int? = nil, search: String = "") {
        guideGroupFilter = group
        guideProfileFilter = profile
        guideChannelFilter = search
    }

    func openSettings(_ category: SettingsCategory) {
        settings.category = category
        selectedTab = .settings
    }

    func channelFilter(_ kind: ChannelFilterKind) -> Int? {
        switch kind {
        case .group: guideGroupFilter
        case .profile: guideProfileFilter
        }
    }

    /// Picking a group or a profile drops the other, and the search; picking
    /// "All" leaves them alone.
    func selectChannelFilter(_ kind: ChannelFilterKind, _ value: Int?) {
        switch (kind, value) {
        case (.group, nil): guideGroupFilter = nil
        case (.profile, nil): guideProfileFilter = nil
        case (.group, let id): filterGuide(group: id)
        case (.profile, let id): filterGuide(profile: id)
        }
    }
}
