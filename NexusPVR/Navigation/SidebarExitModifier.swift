//
//  SidebarExitModifier.swift
//  PVR Client
//
//  On tvOS, Menu and a move left past the edge go back to the sidebar
//

import SwiftUI

struct SidebarExitModifier: ViewModifier {
    #if os(tvOS)
    @Environment(\.requestSidebarFocus) private var requestSidebarFocus
    #endif

    func body(content: Content) -> some View {
        #if os(tvOS)
        content
            .onExitCommand(perform: requestSidebarFocus)
            .onMoveCommand { direction in
                if direction == .left { requestSidebarFocus() }
            }
        #else
        content
        #endif
    }
}

extension View {
    func exitsToSidebar() -> some View {
        modifier(SidebarExitModifier())
    }
}
