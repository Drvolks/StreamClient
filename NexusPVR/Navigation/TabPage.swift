//
//  TabPage.swift
//  nextpvr-apple-client
//
//  The page of the selected tab. Each platform brings its own guide.
//

import SwiftUI

struct TabPage<Guide: View>: View {
    let tab: Tab
    @ViewBuilder let guide: Guide

    var body: some View {
        switch tab {
        case .guide: guide
        case .channels: ChannelsView()
        case .recordings: RecordingsListView()
        case .search: SearchView()
        case .settings: SettingsView()
        #if os(tvOS)
        case .topics, .calendar: TopicsView()
        #else
        case .topics: TopicsView()
        case .calendar: CalendarView()
        case .downloads: withSidebarButton(DownloadsView())
        #if DISPATCHERPVR
        case .stats: withSidebarButton(StatsView())
        #endif
        #endif
        #if DISPATCHERPVR
        case .vod: VODView()
        #endif
        }
    }

    /// Downloads and Status have no NavigationStack of their own. On iOS,
    /// without one there's no toolbar to hang the sidebar button on, and the
    /// tab becomes a dead end.
    private func withSidebarButton(_ page: some View) -> some View {
        #if os(iOS)
        NavigationStack { page.sidebarMenuToolbar() }
        #else
        page
        #endif
    }
}
