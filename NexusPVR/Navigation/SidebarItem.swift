//
//  SidebarItem.swift
//  nextpvr-apple-client
//
//  What a sidebar row opens
//

import Foundation

enum SidebarItem: Hashable {
    case tab(Tab)
    case recordingsFilter(RecordingsFilter)
    case recordingsSeries
    case topicKeyword(String)
    /// Topics are managed in Settings.
    case topicManage
    /// The guide or channels page with every channel, or narrowed to a group
    /// or profile. Both pages share the same filter (#105).
    case allChannels(Tab)
    case channels(Tab, ChannelFilterKind, Int)
    #if DISPATCHERPVR
    /// On Demand sub-menu: Movies or Series (#17).
    case vod(VODKind)
    #endif

    func select(in appState: AppState) {
        switch self {
        case .tab(let tab):
            #if os(macOS)
            let resetsFilter = tab == .guide
            #else
            let resetsFilter = tab == .guide || tab == .channels
            #endif
            if resetsFilter { appState.filterGuide() }
            appState.selectedTab = tab
        case .recordingsFilter(let filter):
            appState.setRecordingsFilter(filter, userInitiated: true)
            appState.selectedTab = .recordings
        case .recordingsSeries:
            appState.showRecordingsSeriesMenu(userInitiated: true)
            appState.selectedTab = .recordings
        case .topicKeyword(let keyword):
            appState.selectedTopicKeyword = keyword
            appState.selectedTab = .topics
        case .topicManage:
            appState.openSettings(.topics)
        case .allChannels(let tab):
            appState.filterGuide()
            appState.selectedTab = tab
        case .channels(let tab, let kind, let id):
            appState.selectChannelFilter(kind, id)
            appState.selectedTab = tab
        #if DISPATCHERPVR
        case .vod(let kind):
            appState.showVOD(kind)
            appState.selectedTab = .vod
        #endif
        }
    }

    func isSelected(in appState: AppState) -> Bool {
        let tab = appState.selectedTab
        let showsSeries = appState.showingRecordingsSeriesList || appState.hasSelectedRecordingsSeries
        return switch self {
        case .tab(let own): tab == own
        case .recordingsFilter(let filter): tab == .recordings && !showsSeries && appState.recordingsFilter == filter
        case .recordingsSeries: tab == .recordings && showsSeries
        case .topicKeyword(let keyword): tab == .topics && appState.selectedTopicKeyword == keyword
        case .topicManage: false
        case .allChannels(let own): tab == own && appState.guideGroupFilter == nil && appState.guideProfileFilter == nil
        case .channels(let own, let kind, let id): tab == own && appState.channelFilter(kind) == id
        #if DISPATCHERPVR
        case .vod(let kind): tab == .vod && appState.vodKind == kind
        #endif
        }
    }

    var accessibilityIdentifier: String {
        func page(_ tab: Tab) -> String { tab == .guide ? "guide" : "channel" }
        return switch self {
        case .tab(let tab): "tab-\(tab.rawValue)"
        case .recordingsFilter(let filter): "recordings-filter-\(filter.rawValue)"
        case .recordingsSeries: "recordings-series-menu"
        case .topicKeyword(let keyword): "topic-keyword-\(keyword)"
        case .topicManage: "topic-manage"
        case .allChannels(let tab): "\(page(tab))-all"
        case .channels(let tab, let kind, let id): "\(page(tab))-\(kind.noun)-\(id)"
        #if DISPATCHERPVR
        case .vod(let kind): "vod-kind-\(kind.rawValue)"
        #endif
        }
    }
}
