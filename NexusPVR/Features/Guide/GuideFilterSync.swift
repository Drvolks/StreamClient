//
//  GuideFilterSync.swift
//  PVR Client
//
//  Loads the guide, and keeps its filters and the Channels page's the same
//

import SwiftUI

struct GuideFilterSync: ViewModifier {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache
    @ObservedObject var viewModel: GuideViewModel

    func body(content: Content) -> some View {
        content
            .task {
                await viewModel.loadData(using: client, epgCache: epgCache)
                viewModel.channelSearchText = appState.guideChannelFilter
                viewModel.selectedGroupId = appState.guideGroupFilter
                viewModel.selectedProfileId = appState.guideProfileFilter
            }
            .onChange(of: appState.guideChannelFilter) { _, search in viewModel.channelSearchText = search }
            .onChange(of: appState.guideGroupFilter) { _, group in viewModel.selectedGroupId = group }
            .onChange(of: appState.guideProfileFilter) { _, profile in viewModel.selectedProfileId = profile }
            .onChange(of: viewModel.selectedGroupId) { _, group in
                if group != nil { viewModel.selectedProfileId = nil }
                appState.guideGroupFilter = group
            }
            .onChange(of: viewModel.selectedProfileId) { _, profile in
                if profile != nil { viewModel.selectedGroupId = nil }
                appState.guideProfileFilter = profile
                // The server lists each profile's channels.
                Task { await epgCache.reloadData(using: client, profileId: profile) }
            }
    }
}
