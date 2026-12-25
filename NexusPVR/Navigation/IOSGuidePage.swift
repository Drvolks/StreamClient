//
//  IOSGuidePage.swift
//  nextpvr-apple-client
//
//  The guide with its day navigation and filter button in the toolbar
//

import SwiftUI

#if os(iOS)
struct IOSGuidePage: View {
    @EnvironmentObject private var client: PVRClient
    @EnvironmentObject private var epgCache: EPGCache
    @ObservedObject var guide: GuideViewModel

    var body: some View {
        NavigationStack {
            GuideView()
                .environmentObject(guide)
                .sidebarMenuToolbar()
                .toolbar {
                    ToolbarItem(placement: .principal) { dayPicker }
                    if !epgCache.filterKinds.isEmpty {
                        // Its own toolbar item, like the Channels page's, so
                        // the system gives it the same glass button.
                        ToolbarItem(placement: .automatic) {
                            FilterToggleButton(isShown: $guide.showFilters, isActive: guide.hasActiveFilters)
                        }
                    }
                }
                .toolbarBackground(MidnightPalette.railHead, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var dayPicker: some View {
        HStack(spacing: 6) {
            dayButton("chevron.left", isEnabled: guide.canGoToPreviousDay, move: guide.previousDay)

            Text(guide.selectedDate, format: .dateTime.month(.abbreviated).day())
                .font(.archivo(15, .extraBold))
                .textCase(.uppercase)
                .foregroundStyle(MidnightPalette.ink)

            dayButton("chevron.right", move: guide.nextDay)

            #if DISPATCHERPVR
            // Catch-up (#119) lets the guide browse into the past on iOS, so
            // offer a quick way back once the user has navigated away.
            if !guide.isOnToday {
                Button("Today") { navigate(guide.scrollToNow) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            #endif
        }
    }

    private func dayButton(_ icon: String, isEnabled: Bool = true, move: @escaping () -> Void) -> some View {
        Button { navigate(move) } label: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.accent : Theme.textTertiary)
        }
        .disabled(!isEnabled)
    }

    private func navigate(_ move: () -> Void) {
        guide.navigate(using: client, move)
    }
}
#endif
