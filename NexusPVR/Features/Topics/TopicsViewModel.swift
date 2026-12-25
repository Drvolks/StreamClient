//
//  TopicsViewModel.swift
//  PVR Client
//
//  The programs that match the topics, and those that are going to be recorded
//

import Combine
import Foundation

@MainActor
final class TopicsViewModel: ObservableObject, ActionRunner {
    @Published private(set) var matchingPrograms: [MatchingProgram] = []
    /// Guide events with a recording scheduled or in progress.
    @Published private(set) var scheduledProgramIds: Set<Int> = []
    @Published private(set) var keywords: [String] = []
    @Published private(set) var isLoading = false
    @Published var actionError: String?

    func loadKeywords() {
        keywords = UserPreferences.load().keywords
    }

    /// Does nothing until the guide is loaded. `includesCatchup` adds the past
    /// programs that can still be watched.
    func load(using client: some PVRClientProtocol, cache: EPGCache, includesCatchup: Bool = false) async {
        loadKeywords()
        guard cache.hasLoaded else { return }
        isLoading = true
        defer { isLoading = false }

        var matches: [MatchingProgram] = []
        if !keywords.isEmpty {
            matches = await cache.matchingPrograms(keywords: keywords, includesCatchup: includesCatchup)
        }
        if let (_, recording, scheduled) = try? await client.getAllRecordings() {
            scheduledProgramIds = Set((recording + scheduled).compactMap(\.epgEventId))
            let channels = cache.channelMap
            matches += (recording + scheduled).compactMap {
                MatchingProgram($0, on: $0.channelId.flatMap { channels[$0] }, guideProgram: cache.program(recordedBy: $0))
            }
        }
        matchingPrograms = matches.sorted { $0.program.startDate < $1.program.startDate }
    }
}
