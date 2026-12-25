//
//  ChannelsFocusModifier.swift
//  PVR Client
//
//  Where the remote takes the focus on the Channels page
//

import SwiftUI

#if os(tvOS)
struct ChannelsFocusModifier: ViewModifier {
    @Environment(\.requestSidebarFocus) private var requestSidebarFocus
    let channelIds: [Int]
    let focused: FocusState<Int?>.Binding
    @Binding var openFilter: ChannelFilterKind?
    /// Changes when the page is entered from the sidebar.
    let focusFirstRequest: Int

    @State private var leftEdge = TVLeftEdge<Int>()

    func body(content: Content) -> some View {
        content
            .onMoveCommand { direction in
                if openFilter != nil {
                    // Up and down move in the drawer.
                    if direction == .left || direction == .right { closeDrawer() }
                } else if leftEdge.isLeaving(direction, focused: focused.wrappedValue), focused.wrappedValue != nil {
                    // Only from the leftmost column, as in the guide (#111).
                    requestSidebarFocus()
                }
            }
            .onChange(of: focused.wrappedValue) { leftEdge.focusChanged() }
            .onExitCommand {
                if openFilter != nil { closeDrawer() } else { requestSidebarFocus() }
            }
            .onAppear(perform: focusFirst)
            .onChange(of: channelIds.first) {
                if focused.wrappedValue.map({ !channelIds.contains($0) }) ?? true { focusFirst() }
            }
            .onChange(of: focusFirstRequest) {
                // Now covers a dpad entry, where the page's focus is already
                // resolved; a beat later covers a sidebar row's selection,
                // where it is resolved again once the sidebar is gone.
                focusFirst()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: focusFirst)
            }
    }

    private func focusFirst() {
        focused.wrappedValue = channelIds.first
    }

    private func closeDrawer() {
        withAnimation(.easeInOut(duration: Theme.animationDuration)) { openFilter = nil }
    }
}
#endif
