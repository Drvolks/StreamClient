//
//  EPGCache+Filters.swift
//  PVR Client
//
//  The groups and profiles channels can be narrowed to
//

import Foundation

extension EPGCache {
    /// The channels of a profile, or of a group without one, whose name or
    /// number holds `search`.
    ///
    /// Dispatcharr already narrows the channels loaded for a profile; this
    /// covers those loaded without.
    func channels(profile: Int?, group: Int?, matching search: String = "") -> [Channel] {
        var channels = channels
        if let profile = channelProfiles.first(where: { $0.id == profile }) {
            let ids = Set(profile.channels)
            channels = channels.filter { ids.contains($0.id) }
        } else if let group {
            channels = channels.filter { $0.isMember(ofGroup: group) }
        }
        return channels.matching(search)
    }

    /// The groups that hold at least one channel. The others are never
    /// offered: picking one would leave the page blank.
    var populatedChannelGroups: [ChannelGroup] {
        channelGroups.filter(isPopulated)
    }

    /// The groups whose name holds `search`; none when it is empty.
    func channelGroups(matching search: String) -> [ChannelGroup] {
        populatedChannelGroups.filter { $0.name.lowercased().contains(search.lowercased()) && !search.isEmpty }
    }

    private func isPopulated(_ group: ChannelGroup) -> Bool {
        guideSidebarChannels.contains { $0.isMember(ofGroup: group.id) }
    }

    /// The filters worth offering; empty when there is nothing to pick.
    var filterKinds: [ChannelFilterKind] {
        (channelGroups.contains(where: isPopulated) ? [.group] : []) + (channelProfiles.isEmpty ? [] : [.profile])
    }

    /// The groups or profiles that hold at least one channel.
    func populatedOptions(_ kind: ChannelFilterKind) -> [ChannelFilterOption] {
        switch kind {
        case .group: populatedChannelGroups.map { ChannelFilterOption(name: $0.name, value: $0.id) }
        case .profile:
            channelProfiles.filter { profile in guideSidebarChannels.contains { profile.channels.contains($0.id) } }
                .map { ChannelFilterOption(name: $0.name, value: $0.id) }
        }
    }

    /// Everything first.
    func filterOptions(_ kind: ChannelFilterKind) -> [ChannelFilterOption] {
        let options = switch kind {
        case .group: populatedOptions(.group)
        case .profile: channelProfiles.map { ChannelFilterOption(name: $0.name, value: $0.id) }
        }
        return [ChannelFilterOption(name: kind.allTitle, value: nil)] + options
    }

    func filterName(_ kind: ChannelFilterKind, _ value: Int?) -> String? {
        switch kind {
        case .group: channelGroups.first { $0.id == value }?.name
        case .profile: channelProfiles.first { $0.id == value }?.name
        }
    }

    /// The title of a page narrowed to a group or a profile.
    func channelsTitle(group: Int?, profile: Int?) -> String {
        filterName(.group, group) ?? filterName(.profile, profile) ?? "All Channels"
    }
}
