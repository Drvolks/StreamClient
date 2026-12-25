//
//  GuideSearchViewModel.swift
//  nextpvr-apple-client
//
//  The search field over the guide: counts what matches while the user
//  types, then opens the channels, a group or the programmes found
//

import Combine
import SwiftUI

@MainActor
final class GuideSearchViewModel: ObservableObject {
    static let minimumLength = 2

    @Published var text = ""
    @Published var showsResults = false
    @Published private(set) var channelCount = 0
    @Published private(set) var programCount = 0
    @Published private(set) var groups: [ChannelGroup] = []
    private var searchTask: Task<Void, Never>?
    private var lastSearchedText = ""

    /// Call when `text` changed.
    func search(in epgCache: EPGCache, after delay: Duration = .milliseconds(300)) {
        searchTask?.cancel()
        let query = text
        guard query.count >= Self.minimumLength else {
            showsResults = false
            channelCount = 0
            programCount = 0
            groups = []
            lastSearchedText = ""
            return
        }
        guard query != lastSearchedText else { return }
        searchTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            let channels = epgCache.channels.matching(query).count
            let programs = await epgCache.searchPrograms(query: query).count
            guard !Task.isCancelled else { return }
            channelCount = channels
            programCount = programs
            groups = epgCache.channelGroups(matching: query)
            lastSearchedText = query
            withAnimation(.easeInOut(duration: 0.2)) { showsResults = true }
        }
    }

    func hideResults() {
        withAnimation(.easeInOut(duration: 0.2)) { showsResults = false }
    }

    /// Empties the field and shows every channel again.
    func clear(in appState: AppState) {
        text = ""
        showsResults = false
        appState.filterGuide()
    }

    // MARK: - Results

    func openChannels(in appState: AppState) {
        close()
        appState.filterGuide(search: text)
        appState.selectedTab = .guide
    }

    func open(_ group: ChannelGroup, in appState: AppState) {
        close()
        appState.filterGuide(group: group.id)
        appState.selectedTab = .guide
    }

    func openPrograms(in appState: AppState) {
        close()
        appState.searchQuery = text
        appState.selectedTab = .search
    }

    /// The field's Return key; false when the text is too short to search.
    @discardableResult
    func submit(in appState: AppState) -> Bool {
        guard text.count >= Self.minimumLength else { return false }
        appState.searchQuery = text
        appState.selectedTab = .search
        hideResults()
        return true
    }

    private func close() {
        searchTask?.cancel()
        lastSearchedText = text
        showsResults = false
    }
}
