//
//  SettingsCategoryRows.swift
//  PVR Client
//
//  The settings of one category
//

import SwiftUI

struct SettingsCategoryRows: View {
    let category: SettingsCategory

    @EnvironmentObject private var model: SettingsViewModel
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState

    var body: some View {
        switch category {
        case .server: SettingsServerRows()
        case .general: general
        case .playback: playback
        case .subtitles: subtitles
        case .guide: ForEach(ChannelFilterKind.available, id: \.self) { SettingsSidebarRows(kind: $0) }
        case .topics: SettingsTopicRows()
        case .recordings: recordings
        case .advanced: SettingsAdvancedRows()
        }
    }

    @ViewBuilder
    private var general: some View {
        SettingsPicker(
            "Landing Page",
            selection: Binding { appState.landingTab(for: model.landingTab) } set: { model.landingTab = $0 },
            options: appState.landingOptions.map { ($0.label, $0) },
            identifier: "settings-landing-page-picker"
        )
        SettingsPicker("Theme", selection: $model.theme, label: \.label, identifier: "settings-theme-picker")
        #if os(tvOS)
        SettingsPicker("Text Size", subtitle: "Scales text and rows across the app",
                       selection: $model.uiFontSize, label: \.displayName)
        SettingsPicker("Channels per Row", subtitle: "Fewer per row makes each channel card larger",
                       selection: Binding { ChannelGridLayout.columns(model.channelsPerRow) } set: { model.channelsPerRow = $0 },
                       options: ([nil] + ChannelGridLayout.columnOptions).map { (ChannelGridLayout.label($0), $0) })
        #endif
    }

    @ViewBuilder
    private var playback: some View {
        #if os(tvOS)
        stream
        seekingAndAudio
        #else
        seekingAndAudio
        stream
        #endif
    }

    @ViewBuilder
    private var seekingAndAudio: some View {
        SettingsPicker("Seek Backward", selection: $model.seekBackwardSeconds, options: Self.seconds([5, 10, 15, 30]))
        SettingsPicker("Seek Forward", selection: $model.seekForwardSeconds, options: Self.seconds([15, 30, 45, 60]))
        SettingsPicker("Audio Output", selection: $model.audioChannels, options: [("Auto", "auto"), ("Stereo", "stereo")])
    }

    private static func seconds(_ values: [Int]) -> [(label: String, value: Int)] {
        #if os(tvOS)
        values.map { ("\($0)s", $0) }
        #else
        values.map { ("\($0) seconds", $0) }
        #endif
    }

    @ViewBuilder
    private var stream: some View {
        #if DISPATCHERPVR
        SettingsPicker("Live TV Output Profile", selection: $model.outputProfileId, options: model.outputProfiles(of: client))
        if client.hlsOutputSupported == true {
            SettingsPicker("Live TV Format", subtitle: model.liveStreamFormat.summary, selection: $model.liveStreamFormat,
                           options: LiveStreamFormat.allCases.map { ($0.label(serverFormat: client.serverOutputFormat), $0) },
                           identifier: "settings-live-format")
        }
        #else
        SettingsPicker("Live TV Quality", selection: $model.streamQuality, label: \.label)
        #if !os(tvOS)
        SettingsPicker("On Cellular", subtitle: cellularSummary, selection: $model.cellularStreamQuality,
                       options: [("Same as usual", nil)] + StreamQuality.allCases.map { ($0.label, $0) })
        #endif
        #endif
    }

    #if !DISPATCHERPVR && !os(tvOS)
    private var cellularSummary: String {
        guard let quality = model.cellularStreamQuality else {
            return "Live TV uses the quality above on every network."
        }
        return "Live TV switches to \(quality.label) on cellular, a personal "
            + "hotspot, or in Low Data Mode. Chosen when playback starts — changing network "
            + "mid-program doesn't interrupt the stream."
    }
    #endif

    @ViewBuilder
    private var subtitles: some View {
        SettingsPicker("Subtitles", selection: $model.subtitleMode, label: \.label)
        SettingsPicker("Subtitle Size", selection: $model.subtitleSize, label: \.displayName)
        SettingsToggle(title: "Subtitle Background", isOn: $model.subtitleBackground)
    }

    @ViewBuilder
    private var recordings: some View {
        SettingsToggle(title: "Hide Recording Features", isOn: $model.hideRecordings,
                       identifier: "settings-hide-recordings-toggle")
        if !model.hideRecordings {
            SettingsToggle(
                title: "Verify Recording Durations",
                subtitle: "Reads part of each completed recording's file to flag ones shorter than expected. "
                    + "Sends the server several requests per recording.",
                isOn: $model.verifyRecordingDurations,
                identifier: "settings-verify-recording-durations-toggle"
            )
        }
    }
}
