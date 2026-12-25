//
//  UserPreferences.swift
//  nextpvr-apple-client
//
//  User preferences and settings - synced via iCloud
//

import Foundation

nonisolated struct UserPreferences: Codable {
    var keywords: [String] = []
    var seekBackwardSeconds: Int = 10
    var seekForwardSeconds: Int = 30
    var audioChannels: String = "auto"
    var subtitleMode: SubtitleMode = .manual
    var subtitleSize: SubtitleSize = .medium
    var subtitleBackground: Bool = true
    /// Deinterlacing mode applied by the player (#142). Defaults to `.auto`
    /// so interlaced broadcasts (DVB 1080i50 / 576i50, ATSC 1080i60) play
    /// without combing while progressive channels are left untouched.
    var deinterlaceMode: DeinterlaceMode = .auto
    /// Server-side transcoding profile requested for live TV. Defaults to
    /// `.original`, which keeps the existing direct-stream behaviour: NextPVR
    /// only transcodes when a client asks it to, so an upgrading user sees no
    /// change in bandwidth, quality or CPU load on their server.
    var streamQuality: StreamQuality = .original
    /// Quality used instead of `streamQuality` while on a metered network
    /// (cellular, personal hotspot, or Low Data Mode). Nil means "same as
    /// usual" — the default, so an upgrade changes nothing until asked.
    var cellularStreamQuality: StreamQuality? = nil
    /// Dispatcharr Output Profile requested on live TV URLs (#161). Nil is
    /// Original / pass-through — the default, which leaves every live URL
    /// exactly as before. Unused by the NextPVR variant, which has its own
    /// server-side transcoding via `streamQuality`. Stored as the server's
    /// profile id, so the choice is validated against the connected server's
    /// active profiles at play time rather than trusted blindly.
    var outputProfileId: Int? = nil
    /// Dispatcharr live TV format (#193). Only sent to servers that have HLS
    /// output; MPEG-TS, the default, is what the app always played.
    var liveStreamFormat: LiveStreamFormat = .mpegts
    /// User-selectable tvOS UI font size (#107). Default `.medium`
    /// preserves the pre-feature visual output exactly — existing
    /// users see zero change on first launch after upgrade.
    var uiFontSize: UIFontSize = .medium
    /// Columns in the tvOS Channels grid (#177); nil = Auto, the adaptive
    /// grid. Read it through `ChannelGridLayout.columns(_:)`.
    var channelsPerRow: Int? = nil
    var preferredSubtitleLanguage: String? = nil
    var guideShowGroupsInSidebar: Bool = false
    var guideGroupIds: [Int] = []
    var guideShowProfilesInSidebar: Bool = false
    var guideProfileIds: [Int] = []
    /// The tab the app opens on, as saved; read it through `landingTab`, which
    /// copes with an option this version doesn't know.
    var landingTabRawValue: String = LandingTabOption.guide.rawValue
    /// When true, all recording features (tabs, menus, buttons) are hidden (#110).
    var hideRecordings: Bool = false
    /// When true, the Recordings screen reads the start (and, for MPEG-TS,
    /// the end) of each completed recording's file to check its real length
    /// against the server's. Off by default: with a large library it sends
    /// the server a stream of requests every time the list loads.
    var verifyRecordingDurations: Bool = false
    /// The appearance override (#108); read it through `theme`.
    var themeRawValue: String = AppTheme.system.rawValue
    var updatedAt: Date = .distantPast

    var landingTab: LandingTabOption {
        get { LandingTabOption(rawValue: landingTabRawValue) ?? .guide }
        set { landingTabRawValue = newValue.rawValue }
    }

    var theme: AppTheme {
        get { AppTheme(rawValue: themeRawValue) ?? .system }
        set { themeRawValue = newValue.rawValue }
    }

    /// The single seek step saved before backward and forward were separate.
    private enum LegacyKeys: String, CodingKey {
        case seekTimeSeconds
    }

    init() {}

    /// A setting missing from what was saved keeps its default, so an upgrade
    /// changes nothing until the user does.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        try saved.update(&keywords, forKey: .keywords)
        try saved.update(&seekBackwardSeconds, forKey: .seekBackwardSeconds)
        seekForwardSeconds = try decoder.container(keyedBy: LegacyKeys.self)
            .decodeIfPresent(Int.self, forKey: .seekTimeSeconds) ?? seekForwardSeconds
        try saved.update(&seekForwardSeconds, forKey: .seekForwardSeconds)
        try saved.update(&audioChannels, forKey: .audioChannels)
        try saved.update(&subtitleMode, forKey: .subtitleMode)
        try saved.update(&subtitleSize, forKey: .subtitleSize)
        try saved.update(&subtitleBackground, forKey: .subtitleBackground)
        try saved.update(&deinterlaceMode, forKey: .deinterlaceMode)
        try saved.update(&streamQuality, forKey: .streamQuality)
        try saved.update(&cellularStreamQuality, forKey: .cellularStreamQuality)
        try saved.update(&outputProfileId, forKey: .outputProfileId)
        // A later version may have saved a format this one doesn't know.
        try? saved.update(&liveStreamFormat, forKey: .liveStreamFormat)
        try saved.update(&uiFontSize, forKey: .uiFontSize)
        try saved.update(&channelsPerRow, forKey: .channelsPerRow)
        try saved.update(&preferredSubtitleLanguage, forKey: .preferredSubtitleLanguage)
        try saved.update(&guideShowGroupsInSidebar, forKey: .guideShowGroupsInSidebar)
        try saved.update(&guideGroupIds, forKey: .guideGroupIds)
        try saved.update(&guideShowProfilesInSidebar, forKey: .guideShowProfilesInSidebar)
        try saved.update(&guideProfileIds, forKey: .guideProfileIds)
        try saved.update(&landingTabRawValue, forKey: .landingTabRawValue)
        try saved.update(&hideRecordings, forKey: .hideRecordings)
        try saved.update(&verifyRecordingDurations, forKey: .verifyRecordingDurations)
        try saved.update(&themeRawValue, forKey: .themeRawValue)
        try saved.update(&updatedAt, forKey: .updatedAt)
    }

    private static let storageKey = "UserPreferences"
    private static var ubiquitousStore: NSUbiquitousKeyValueStore { NSUbiquitousKeyValueStore.default }

    /// In-memory store for demo mode — when set, load/save bypass persistence
    nonisolated(unsafe) static var demoStore: UserPreferences?

    static func load() -> UserPreferences {
        if let demo = demoStore { return demo }

        // The keywords come from their own store, which merges per keyword:
        // the copy in this blob may be another device's older list.
        let stored = stored()
        var prefs = stored ?? UserPreferences()
        prefs.keywords = TopicKeywordStore.load().keywords
        if stored != nil || !prefs.keywords.isEmpty { persist(prefs) }
        return prefs
    }

    /// Changes the saved preferences and returns them.
    @discardableResult
    static func update(_ change: (inout UserPreferences) -> Void) -> UserPreferences {
        var prefs = load()
        change(&prefs)
        prefs.save()
        return prefs
    }

    /// The newer of this device's copy and the one in iCloud.
    private static func stored() -> UserPreferences? {
        func decode(_ data: Data) -> UserPreferences? { try? JSONDecoder().decode(UserPreferences.self, from: data) }
        return resolvePersistence(
            local: UserDefaults.standard.data(forKey: storageKey).flatMap(decode),
            cloud: ubiquitousStore.data(forKey: storageKey).flatMap(decode)
        )
    }

    /// The keywords saved in the preferences before `TopicKeywordStore`
    /// existed, for its one-time import.
    static func storedKeywords() -> [String] { stored()?.keywords ?? [] }

    func save() {
        if Self.demoStore != nil {
            Self.demoStore = self
        } else {
            var prefs = self
            prefs.updatedAt = Date()
            // Keywords are edited through `TopicKeywordStore.edit`; this copy
            // may be stale.
            prefs.keywords = TopicKeywordStore.load().keywords
            Self.persist(prefs)
        }
        NotificationCenter.default.post(name: .preferencesDidSync, object: nil)
    }

    static func loadFromAppGroup() -> UserPreferences {
        guard let data = UserDefaults(suiteName: ServerConfig.appGroupSuite)?.data(forKey: storageKey),
              let prefs = try? JSONDecoder().decode(UserPreferences.self, from: data) else {
            return UserPreferences()
        }
        return prefs
    }

    /// Call this to start observing iCloud sync changes
    static func startObservingSync(onChange: @escaping @Sendable () -> Void) {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: ubiquitousStore,
            queue: .main
        ) { _ in
            onChange()
        }
    }

    static func resolvePersistence(local: UserPreferences?, cloud: UserPreferences?) -> UserPreferences? {
        guard let local, let cloud else { return local ?? cloud }
        return local.updatedAt >= cloud.updatedAt ? local : cloud
    }

    private static func persist(_ prefs: UserPreferences) {
        guard let data = try? JSONEncoder().encode(prefs) else { return }

        // Save to iCloud for sync
        ubiquitousStore.set(data, forKey: storageKey)
        ubiquitousStore.synchronize()

        // Also save locally as backup
        UserDefaults.standard.set(data, forKey: storageKey)

        // Save to App Group for Top Shelf extension
        UserDefaults(suiteName: ServerConfig.appGroupSuite)?.set(data, forKey: storageKey)
    }
}
