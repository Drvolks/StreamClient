//
//  NoChannelsMessage.swift
//  PVR Client
//
//  Says why the guide or the Channels page is empty
//

import SwiftUI

struct NoChannelsMessage: View {
    let hasFilters: Bool
    let onClearFilters: () -> Void

    var body: some View {
        if hasFilters {
            // Not `tvOSFocusableEmptyState()`: it would take the focus from
            // the button, and the filters could never be cleared.
            PageMessage(
                systemImage: "line.3.horizontal.decrease.circle", title: "No channels match filters",
                actionTitle: "Clear Filters", action: onClearFilters
            )
            #if os(tvOS)
            // Makes the centred button reachable from the header's fields.
            .focusSection()
            #endif
        } else {
            PageMessage(systemImage: "tv", title: "No channels available", detail: Brand.configureServerMessage)
                .tvOSFocusableEmptyState()
        }
    }
}
