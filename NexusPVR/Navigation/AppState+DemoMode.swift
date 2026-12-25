//
//  AppState+DemoMode.swift
//  PVR Client
//
//  `--demo-mode`: the built-in demo server, for screenshots and UI tests
//

import Foundation

extension AppState {
    /// The preferences live in memory, so this never touches real settings.
    ///
    /// - `--demo-landing <LandingTabOption raw value>`
    /// - `--demo-channels-per-row 3` fixes the tvOS Channels grid (#177)
    static func prepareDemoMode() {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--demo-mode") else { return }
        ServerConfig(host: "demo", port: 8866).save()
        var preferences = UserPreferences()
        preferences.keywords = arguments.contains("--ui-testing-empty-topics")
            ? ["__no_topic_matches__"] : DemoDataProvider.keywords
        preferences.landingTab = demoArgument("--demo-landing").flatMap(LandingTabOption.init) ?? preferences.landingTab
        preferences.channelsPerRow = demoArgument("--demo-channels-per-row").flatMap { Int($0) }
        UserPreferences.demoStore = preferences
    }

    /// The value after a launch argument; nil outside demo mode.
    static func demoArgument(_ flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--demo-mode"), let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// Opens a sub-page at launch, for screenshots and UI tests. Demo mode
    /// only; see also `--demo-tab` in `initialLandingTab()`.
    ///
    /// - `--demo-recordings Scheduled | Series | <series name>`
    /// - `--demo-vod Movies | Series | <title>` (Dispatcharr)
    /// - `--demo-settings <category title>`, e.g. `Topics`
    func applyDemoPageArguments() {
        if let recordings = Self.demoArgument("--demo-recordings") {
            if recordings == "Series" {
                showRecordingsSeriesMenu(userInitiated: true)
            } else if let filter = RecordingsFilter(rawValue: recordings) {
                setRecordingsFilter(filter, userInitiated: true)
            } else {
                selectRecordingsSeries(named: recordings, userInitiated: true)
            }
        }
        #if DISPATCHERPVR
        if let vod = Self.demoArgument("--demo-vod") {
            if let kind = VODKind(rawValue: vod) {
                showVOD(kind)
            } else if let title = DemoVODLibrary.item(named: vod) {
                vodKind = title.kind
                selectedVODItem = title
            }
        }
        #endif
        if let title = Self.demoArgument("--demo-settings"),
           let category = SettingsCategory.allCases.first(where: { $0.title == title }) {
            settings.category = category
        }
    }
}
