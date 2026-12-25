//
//  SettingsViewModel.swift
//  PVR Client
//
//  The preferences being edited in Settings. Each one is a property of this
//  model: `$model.theme` is a binding that saves what it is set to.
//

import Foundation
import Combine

@MainActor
@dynamicMemberLookup
final class SettingsViewModel: ObservableObject {
    @Published private var preferences = UserPreferences.load()
    /// The topic being typed.
    @Published var newTopic = ""

    /// Saving tells the rest of the app (`preferencesDidSync`), which applies
    /// the theme, the text size and so on.
    subscript<Value: Equatable>(dynamicMember keyPath: WritableKeyPath<UserPreferences, Value>) -> Value {
        get { preferences[keyPath: keyPath] }
        set {
            guard newValue != preferences[keyPath: keyPath] else { return }
            preferences = .update { $0[keyPath: keyPath] = newValue }
        }
    }

    /// Something was saved, here or on another device.
    func reload() {
        preferences = .load()
    }

    // MARK: - Sidebar

    /// Hiding the groups or the profiles also stops filtering by one.
    func showInSidebar(_ kind: ChannelFilterKind, _ isShown: Bool, appState: AppState) {
        self[dynamicMember: kind.showsInSidebar] = isShown
        if !isShown { clearFilter(kind, in: appState) }
    }

    func toggleInSidebar(_ kind: ChannelFilterKind, _ id: Int, appState: AppState) {
        var ids = self[dynamicMember: kind.sidebarIds]
        if let index = ids.firstIndex(of: id) { ids.remove(at: index) } else { ids.append(id) }
        self[dynamicMember: kind.sidebarIds] = ids
        if !ids.isEmpty, !ids.contains(id), appState.channelFilter(kind) == id { clearFilter(kind, in: appState) }
    }

    private func clearFilter(_ kind: ChannelFilterKind, in appState: AppState) {
        appState.selectChannelFilter(kind, nil)
        appState.guideChannelFilter = ""
    }

    // MARK: - Topics

    func addTopic() {
        let topic = newTopic.trimmingCharacters(in: .whitespaces)
        newTopic = ""
        if !topic.isEmpty { editTopics { $0.add(topic) } }
    }

    func removeTopic(_ topic: String) {
        editTopics { $0.remove(topic) }
    }

    func moveTopic(_ topic: String, by offset: Int) {
        editTopics { $0.move(topic, by: offset) }
    }

    /// Each edit goes to the keyword store on its own, timestamped, so it
    /// merges with edits made elsewhere.
    private func editTopics(_ change: (inout TopicKeywordStore) -> Void) {
        TopicKeywordStore.edit(change)
        NotificationCenter.default.post(name: .preferencesDidSync, object: nil)
        reload()
    }

    // MARK: - Server

    func unlinkServer(client: PVRClient, appState: AppState) {
        client.disconnect()
        ServerConfig.clear()
        client.updateConfig(.default)
        appState.filterGuide()
        appState.searchQuery = ""
        appState.settings = SettingsNavigation()
        #if DISPATCHERPVR
        client.useOutputEndpoints = false
        appState.userLevel = 10
        #endif
    }

    // MARK: - Index and hints

    /// One line under each category in the index.
    func summary(of category: SettingsCategory, client: PVRClient, appState: AppState, epgCache: EPGCache) -> String {
        switch category {
        case .server:
            client.config.displayAddress.nonEmpty ?? "Not configured"
        case .general:
            "\(appState.landingTab(for: self.landingTab).label) · \(self.theme.label)"
        case .playback:
            "\(streamLabel(client: client)) · \(self.seekBackwardSeconds)s / \(self.seekForwardSeconds)s"
        case .subtitles:
            [self.subtitleMode.label, self.subtitleSize.displayName, self.subtitleBackground ? "background" : "no background"]
                .joined(separator: " · ")
        case .guide:
            ChannelFilterKind.available.map { sidebarSummary($0, epgCache: epgCache) }.joined(separator: " · ")
        case .topics:
            self.keywords.isEmpty ? "None" : self.keywords.joined(separator: " · ")
        case .recordings:
            self.hideRecordings ? "Hidden" : self.verifyRecordingDurations ? "Shown · Durations verified" : "Shown"
        case .advanced:
            "Deinterlacing: \(self.deinterlaceMode.label)"
        }
    }

    /// Counts only the ticks that still match a listed group or profile: the
    /// saved ids can outlive one deleted on the server.
    private func sidebarSummary(_ kind: ChannelFilterKind, epgCache: EPGCache) -> String {
        guard self[dynamicMember: kind.showsInSidebar] else { return "\(kind.title)s off" }
        let ids = self[dynamicMember: kind.sidebarIds]
        return epgCache.populatedOptions(kind).filter { $0.value.map(ids.contains) == true }.count.counted(kind.noun)
    }

    private func streamLabel(client: PVRClient) -> String {
        #if DISPATCHERPVR
        outputProfiles(of: client).first { $0.value == self.outputProfileId }?.label ?? "Original"
        #else
        self.streamQuality.label
        #endif
    }

    /// The hint under a category's rows; Playback explains the selected stream
    /// setting, which may be unavailable.
    func hint(for category: SettingsCategory, client: PVRClient) -> String {
        guard category == .playback else { return category.hint }
        #if DISPATCHERPVR
        return DispatcharrOutputProfile.summary(selected: self.outputProfileId, available: client.outputProfiles)
        #else
        return self.streamQuality.summary + " Applies to the next channel you play."
        #endif
    }

    #if DISPATCHERPVR
    func outputProfiles(of client: PVRClient) -> [(label: String, value: Int?)] {
        DispatcharrOutputProfile.choices(selected: self.outputProfileId, available: client.outputProfiles)
    }
    #endif
}
