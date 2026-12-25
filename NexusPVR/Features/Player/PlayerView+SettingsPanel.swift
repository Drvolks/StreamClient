//
//  PlayerView+SettingsPanel.swift
//  nextpvr-apple-client
//
//  The panel beside the video: statistics and chapters, audio tracks,
//  subtitles
//

import SwiftUI

extension PlayerView {
    private static let panelTopID = "player-panel-top"

    func openSettingsPanel() {
        withAnimation(.easeInOut(duration: 0.25)) { showSettingsPanel = true }
        refreshTracks()
        showControls = true
        hideControlsTask?.cancel()
        focusedPanelRow = -1
    }

    func dismissSettingsPanel() {
        withAnimation(.easeInOut(duration: 0.25)) { showSettingsPanel = false }
        scheduleHideControls()
        focusedPanelRow = -1
    }

    var streamSettingsPanel: some View {
        HStack(spacing: 0) {
            #if os(tvOS)
            Spacer()
            #else
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: dismissSettingsPanel)
            #endif

            VStack(alignment: .leading, spacing: 0) {
                settingsTabBar
                    .padding(.top, Theme.spacingMD)

                Divider()
                    .background(Color.white.opacity(0.2))

                ScrollViewReader { proxy in
                    ScrollView {
                        panelContent
                            .padding(Theme.spacingMD)
                            .id(Self.panelTopID)
                    }
                    #if os(tvOS)
                    // The remote moves an index, not the focus, so nothing else
                    // brings the chapters below the statistics into view.
                    .onChange(of: focusedPanelRow) { _, row in
                        guard settingsTab == .video else { return }
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if row < 0 {
                                proxy.scrollTo(Self.panelTopID, anchor: .top)
                            } else {
                                proxy.scrollTo(row, anchor: .center)
                            }
                        }
                    }
                    #endif
                }
            }
            .frame(width: Theme.playerPanelWidth)
            .background(Color.black.opacity(0.9))
        }
    }

    private var settingsTabBar: some View {
        HStack(spacing: 0) {
            ForEach(StreamSettingsTab.allCases, id: \.self) { tab in
                Button {
                    settingsTab = tab
                } label: {
                    VStack(spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: tab.icon)
                            Text(tab.rawValue)
                                .fontWeight(.semibold)
                        }
                        .font(Theme.playerPanelLabel)
                        .foregroundStyle(settingsTab == tab ? Theme.accent : .white.opacity(0.6))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)

                        Rectangle()
                            .fill(settingsTab == tab ? Theme.accent : Color.clear)
                            .frame(height: 2)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Theme.spacingSM)
    }

    @ViewBuilder
    private var panelContent: some View {
        switch settingsTab {
        case .video:
            VStack(alignment: .leading, spacing: 6) {
                VideoStatsSection(profile: dispatchProfileBadge) { await surface?.videoStats() }
                if isSeekable {
                    Divider()
                        .background(.gray.opacity(0.5))
                        .padding(.vertical, Theme.spacingSM)
                    rowViews(panelRows.filter { $0.icon != nil })
                        .padding(.bottom, 4)
                    heading(isRecordingInProgress ? "Recorded Chapters" : "Chapters")
                    rowViews(panelRows.filter { $0.icon == nil })
                }
            }
        case .audio:
            VStack(alignment: .leading, spacing: 0) {
                if let audioChannelLayout {
                    heading("Current Audio")
                    Text(tracks("audio").first(where: \.isSelected)?.audioDetail ?? audioChannelLayout)
                        .font(Theme.playerPanelText)
                        .foregroundStyle(.white)
                        .padding(.bottom, Theme.spacingMD)
                }
                if panelRows.isEmpty {
                    emptyNotice("No audio tracks available")
                } else {
                    heading("Audio Tracks")
                    rowViews(panelRows)
                }
            }
        case .subtitles:
            VStack(alignment: .leading, spacing: 0) {
                heading("Subtitle Tracks")
                rowViews(panelRows)
                if panelRows.count == 1 {
                    emptyNotice("No subtitle tracks available")
                        .padding(.horizontal, Theme.spacingMD)
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(Theme.playerPanelLabel)
            .foregroundStyle(.gray)
            .padding(.bottom, 4)
    }

    private func emptyNotice(_ text: String) -> some View {
        Text(text)
            .font(Theme.playerPanelText)
            .foregroundStyle(.gray)
            .padding(.vertical, Theme.spacingMD)
    }

    private func rowViews(_ rows: [PlayerPanelRow]) -> some View {
        ForEach(rows) { PlayerPanelRowView(row: $0, isFocused: $0.id == focusedPanelRow) }
    }

    // MARK: - Rows

    /// What can be chosen in the current tab, in order.
    var panelRows: [PlayerPanelRow] {
        switch settingsTab {
        case .video:
            chapterRows
        case .audio:
            tracks("audio").enumerated().map { index, track in
                trackRow(track, id: index) { surface?.player?.setAudioTrack(track.id) }
            }
        case .subtitles:
            [PlayerPanelRow(id: 0, title: "None", isSelected: !tracks("sub").contains(where: \.isSelected)) {
                chooseSubtitle(nil)
            }] + tracks("sub").enumerated().map { index, track in
                trackRow(track, id: index + 1) { chooseSubtitle(track) }
            }
        }
    }

    private var chapterRows: [PlayerPanelRow] {
        guard isSeekable else { return [] }
        let latest = isRecordingInProgress ? [
            PlayerPanelRow(id: 0, title: "Jump to Latest", time: latestPosition, icon: "forward.end.fill") {
                seek(to: latestPosition)
            }
        ] : []
        let length = duration / 10
        return latest + (0..<10).map { index in
            let start = length * Double(index)
            return PlayerPanelRow(
                id: latest.count + index,
                title: "Chapter \(index + 1)",
                time: start,
                isSelected: currentPosition >= start && (index == 9 || currentPosition < start + length)
            ) { seek(to: start) }
        }
    }

    private func trackRow(_ track: MPVTrack, id: Int, choose: @escaping () -> Void) -> PlayerPanelRow {
        PlayerPanelRow(id: id, title: track.displayName, detail: track.audioDetail, isSelected: track.isSelected) {
            choose()
            refreshTracks()
        }
    }

    // MARK: - Tracks

    private func tracks(_ type: String) -> [MPVTrack] {
        trackList.filter { $0.type == type }
    }

    private func refreshTracks() {
        trackList = surface?.player?.getTrackList() ?? []
    }

    private func chooseSubtitle(_ track: MPVTrack?) {
        surface?.player?.setSubtitleTrack(track?.id)
        refreshTracks()
        var preferences = UserPreferences.load()
        guard preferences.subtitleMode == .auto else { return }
        preferences.preferredSubtitleLanguage = track.flatMap { $0.lang ?? $0.codec }
        preferences.save()
    }

    func autoSelectSubtitleIfNeeded() {
        let preferences = UserPreferences.load()
        guard preferences.subtitleMode == .auto, let preferred = preferences.preferredSubtitleLanguage else { return }
        let subtitles = surface?.player?.getTrackList().filter { $0.type == "sub" } ?? []
        // Match by language first, then fall back to codec (e.g. "eia_608" for CC)
        if let match = subtitles.first(where: { $0.lang == preferred }) ?? subtitles.first(where: { $0.codec == preferred }) {
            surface?.player?.setSubtitleTrack(match.id)
        }
    }
}
