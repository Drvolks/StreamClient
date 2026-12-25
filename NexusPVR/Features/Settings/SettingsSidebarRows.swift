//
//  SettingsSidebarRows.swift
//  PVR Client
//
//  Settings > Guide: the channel groups or profiles listed in the sidebar
//

import SwiftUI

struct SettingsSidebarRows: View {
    let kind: ChannelFilterKind

    @EnvironmentObject private var model: SettingsViewModel
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var epgCache: EPGCache

    var body: some View {
        SettingsToggle(title: "Show \(kind.title)s in Sidebar", isOn: isShown)
        #if os(tvOS)
        if isShown.wrappedValue { choices }
        #else
        VStack(alignment: .leading, spacing: 0) { choices }
            .padding(.vertical, 4)
            .opacity(isShown.wrappedValue ? 1 : 0.4)
            .disabled(!isShown.wrappedValue)
        #endif
    }

    private var isShown: Binding<Bool> {
        Binding { model[dynamicMember: kind.showsInSidebar] } set: { model.showInSidebar(kind, $0, appState: appState) }
    }

    @ViewBuilder
    private var choices: some View {
        let options = epgCache.populatedOptions(kind)
        if options.isEmpty {
            SettingsNote(text: hasNone ? "No channel \(kind.noun)s available" : "No channels in any \(kind.noun)")
        } else {
            ForEach(options) { option in
                if let id = option.value {
                    SettingsCheckbox(title: option.name, isChecked: model[dynamicMember: kind.sidebarIds].contains(id)) {
                        model.toggleInSidebar(kind, id, appState: appState)
                    }
                }
            }
        }
    }

    private var hasNone: Bool {
        kind == .group ? epgCache.channelGroups.isEmpty : epgCache.channelProfiles.isEmpty
    }
}
