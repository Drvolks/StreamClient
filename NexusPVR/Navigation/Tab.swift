//
//  Tab.swift
//  nextpvr-apple-client
//
//  Navigation tab enumeration
//

import Foundation

enum Tab: String, Identifiable, Codable {
    case guide = "Guide"
    case channels = "Channels"
    case recordings = "Recordings"
    #if DISPATCHERPVR
    /// Dispatcharr's on-demand library: movies and series (#17).
    case vod = "On Demand"
    #endif
    case topics = "Topics"
    case calendar = "Calendar"
    case search = "Search"
    #if !os(tvOS)
    case downloads = "Downloads"
    #endif
    #if DISPATCHERPVR && !os(tvOS)
    case stats = "Status"
    #endif
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .guide: return "calendar"
        case .channels: return "tv"
        case .topics: return "star.fill"
        case .calendar: return "calendar.badge.clock"
        case .search: return "magnifyingglass"
        case .recordings: return "recordingtape"
        #if DISPATCHERPVR
        case .vod: return "film.stack"
        #endif
        #if !os(tvOS)
        case .downloads: return "arrow.down.circle"
        #endif
        #if DISPATCHERPVR && !os(tvOS)
        case .stats: return "chart.bar.fill"
        #endif
        case .settings: return "gear"
        }
    }

    var label: String { rawValue }

    /// True for the On Demand tab; always false where it doesn't exist.
    var isVOD: Bool {
        #if DISPATCHERPVR
        return self == .vod
        #else
        return false
        #endif
    }

    /// Tabs shown in the sidebar. Search is part of the guide page, and tvOS
    /// has no Status page (Dispatcharr). `showsVOD` adds On
    /// Demand right under Recordings; it is only ever true on Dispatcharr,
    /// when the server has movies or series to offer (#17).
    static func sidebarTabs(userLevel: Int, hideRecordings: Bool = false, showsVOD: Bool = false) -> [Tab] {
        var tabs: [Tab] = [.guide, .channels]
        if userLevel >= 1 && !hideRecordings { tabs.append(.recordings) }
        #if DISPATCHERPVR
        if showsVOD { tabs.append(.vod) }
        #endif
        tabs.append(.topics)
        #if !os(tvOS)
        tabs += [.calendar, .downloads]
        #if DISPATCHERPVR
        if userLevel >= 1 { tabs.append(.stats) }
        #endif
        #endif
        return tabs + [.settings]
    }
}
