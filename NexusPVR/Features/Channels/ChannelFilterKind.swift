//
//  ChannelFilterKind.swift
//  PVR Client
//
//  What the guide and the Channels page can be narrowed to
//

import Foundation

nonisolated enum ChannelFilterKind: Hashable {
    case group
    /// Dispatcharr only.
    case profile

    var title: String {
        switch self {
        case .group: "Group"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .group: "folder.fill"
        case .profile: "person.fill"
        }
    }

    var allTitle: String { "All \(title)s" }
    var noun: String { title.lowercased() }

    /// The kinds this app's server has.
    static var available: [ChannelFilterKind] {
        #if DISPATCHERPVR
        [.group, .profile]
        #else
        [.group]
        #endif
    }

    /// Whether the sidebar lists them.
    var showsInSidebar: WritableKeyPath<UserPreferences, Bool> {
        self == .group ? \.guideShowGroupsInSidebar : \.guideShowProfilesInSidebar
    }

    /// The ones ticked in Settings; none means all.
    var sidebarIds: WritableKeyPath<UserPreferences, [Int]> {
        self == .group ? \.guideGroupIds : \.guideProfileIds
    }
}
