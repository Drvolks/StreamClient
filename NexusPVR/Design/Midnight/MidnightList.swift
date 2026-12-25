//
//  MidnightList.swift
//  PVR Client
//
//  The list of a Midnight page: a List on iOS, for its swipe actions and pull
//  to refresh, a lazy stack elsewhere
//

import SwiftUI

struct MidnightList<Content: View>: View {
    var refresh: (@MainActor @Sendable () async -> Void)?
    @ViewBuilder let content: Content

    var body: some View {
        #if os(iOS)
        List {
            Group {
                content
                // Clears the tab bar.
                Color.clear.frame(height: 96)
            }
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await refresh?() }
        #elseif os(macOS)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 20)
                .padding(.bottom, Theme.spacingLG)
        }
        #else
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) { content }
                .padding(.horizontal, Theme.spacingLG)
                .padding(.vertical, Theme.spacingMD)
        }
        #endif
    }
}
