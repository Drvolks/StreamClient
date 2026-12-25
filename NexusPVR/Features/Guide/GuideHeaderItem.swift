//
//  GuideHeaderItem.swift
//  PVR Client
//
//  What the remote can select in the header of the tvOS guide
//

import Foundation

nonisolated enum GuideHeaderItem: Hashable {
    case previousDay, nextDay, search
    case filter(ChannelFilterKind)
    case refresh

    static func all(filters: [ChannelFilterKind]) -> [GuideHeaderItem] {
        [.previousDay, .nextDay, .search] + filters.map(GuideHeaderItem.filter) + [.refresh]
    }
}
