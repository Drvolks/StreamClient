//
//  GuideSearchResults.swift
//  nextpvr-apple-client
//
//  What the guide search found, by kind
//

import SwiftUI

#if !os(tvOS)
struct GuideSearchResults: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var search: GuideSearchViewModel
    var onOpen: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            row("Channels", icon: "tv", detail: "(\(search.channelCount))") { search.openChannels(in: appState) }
                .disabled(search.channelCount == 0)

            if !search.groups.isEmpty {
                Divider().overlay(Theme.surfaceHighlight)
                ForEach(search.groups) { group in
                    row(group.name, icon: "folder", detail: "Group", isCaption: true) { search.open(group, in: appState) }
                }
            }

            Divider().overlay(Theme.surfaceHighlight)
            row("Programs", icon: "film", detail: "(\(search.programCount))") { search.openPrograms(in: appState) }
                .disabled(search.programCount == 0)
        }
        #if os(macOS)
        .buttonStyle(.plain)
        #endif
    }

    private func row(
        _ title: String, icon: String, detail: String, isCaption: Bool = false, open: @escaping () -> Void
    ) -> some View {
        Button {
            open()
            onOpen()
        } label: {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 24)
                Text(title)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(detail)
                    .font(isCaption ? .caption : .body)
                    .foregroundStyle(isCaption ? Theme.textTertiary : Theme.textSecondary)
            }
            .padding(.horizontal, Theme.spacingMD)
            .padding(.vertical, 12)
        }
    }
}
#endif
