//
//  SidebarSection.swift
//  nextpvr-apple-client
//
//  A tab in the sidebar with the rows under it
//

import Foundation

struct SidebarSection: Identifiable {
    let tab: Tab
    let rows: [SidebarRow]

    var id: Tab { tab }

    /// Whether the tab only heads its rows. The guide and channels pages have
    /// rows when groups or profiles are shown in the sidebar.
    var isHeader: Bool { tab == .recordings || tab == .topics || tab.isVOD || !rows.isEmpty }

    /// The row for what is on screen, else the section's first one.
    func currentItem(in appState: AppState) -> SidebarItem {
        (rows.first { $0.item.isSelected(in: appState) } ?? rows.first)?.item ?? .tab(tab)
    }

    static func all(appState: AppState, epgCache: EPGCache, preferences: UserPreferences) -> [SidebarSection] {
        all(appState: appState, preferences: preferences, channelOptions: epgCache.populatedOptions)
    }

    static func all(
        appState: AppState, preferences: UserPreferences, channelOptions: (ChannelFilterKind) -> [ChannelFilterOption]
    ) -> [SidebarSection] {
        let tabs = Tab.sidebarTabs(
            userLevel: appState.userLevel, hideRecordings: appState.hideRecordings, showsVOD: appState.showsVOD
        )
        return tabs.map { tab in
            let rows: [SidebarRow] = switch tab {
            case .recordings: recordingRows(appState)
            case .topics: topicRows(appState)
            case .guide, .channels: channelRows(tab, preferences: preferences, options: channelOptions)
            #if DISPATCHERPVR
            case .vod: appState.vodCounts.availableKinds.map { SidebarRow(item: .vod($0), label: $0.title) }
            #endif
            default: []
            }
            return SidebarSection(tab: tab, rows: rows)
        }
    }

    private static func recordingRows(_ appState: AppState) -> [SidebarRow] {
        var rows = [
            SidebarRow(item: .recordingsFilter(.completed), label: "Completed"),
            SidebarRow(item: .recordingsFilter(.scheduled), label: "Scheduled"),
            SidebarRow(item: .recordingsSeries, label: "Series")
        ]
        if appState.recordingsHasActive {
            rows.insert(SidebarRow(item: .recordingsFilter(.recording), label: "Active (\(appState.activeRecordingCount))"), at: 0)
        }
        return rows
    }

    private static func topicRows(_ appState: AppState) -> [SidebarRow] {
        #if os(tvOS)
        // With no topic yet, one row leads to Settings so the section isn't empty.
        if appState.topicKeywords.isEmpty { return [SidebarRow(item: .topicManage, label: "Add topics")] }
        #endif
        return appState.topicKeywords.map { SidebarRow(item: .topicKeyword($0), label: $0) }
    }

    /// The group and profile shortcuts chosen in Settings, listed under both
    /// the guide and the channels page (#105, #158).
    private static func channelRows(
        _ tab: Tab, preferences: UserPreferences, options: (ChannelFilterKind) -> [ChannelFilterOption]
    ) -> [SidebarRow] {
        let kinds = ChannelFilterKind.available.filter { preferences[keyPath: $0.showsInSidebar] }
        var rows: [SidebarRow] = []
        #if !os(iOS)
        // On iOS the tab above the rows shows every channel.
        if !kinds.isEmpty { rows.append(SidebarRow(item: .allChannels(tab), label: "All Channels")) }
        #endif
        for kind in kinds {
            let chosen = preferences[keyPath: kind.sidebarIds]
            for option in options(kind) {
                guard let id = option.value, chosen.isEmpty || chosen.contains(id) else { continue }
                rows.append(SidebarRow(item: .channels(tab, kind, id), label: option.name))
            }
        }
        return rows
    }
}
