//
//  SidebarMenuToolbar.swift
//  nextpvr-apple-client
//
//  The sidebar menu button in a page's toolbar
//

import SwiftUI

#if os(iOS)
struct SidebarMenuToolbar: ViewModifier {
    @Environment(\.openSidebar) private var openSidebar
    @EnvironmentObject private var appState: AppState

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: openSidebar) {
                        Image(systemName: "line.3.horizontal")
                            .overlay(alignment: .topTrailing) {
                                if hasBadge {
                                    Circle()
                                        .fill(Theme.recording)
                                        .frame(width: 10, height: 10)
                                        .offset(x: 2, y: -2)
                                }
                            }
                    }
                    .accessibilityIdentifier("nav-expand-button")
                }
            }
    }

    private var hasBadge: Bool {
        appState.activeStreamCount > 0 || appState.hasM3UErrors || appState.recordingsHasActive
    }
}

extension View {
    func sidebarMenuToolbar() -> some View {
        modifier(SidebarMenuToolbar())
    }
}
#endif
