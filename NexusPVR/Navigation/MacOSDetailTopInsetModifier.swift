//
//  MacOSDetailTopInsetModifier.swift
//  nextpvr-apple-client
//
//  Room for the title bar above a page
//

import SwiftUI

#if os(macOS)
struct MacOSDetailTopInsetModifier: ViewModifier {
    let tab: Tab
    @State private var isFullScreen = NSApp.keyWindow?.styleMask.contains(.fullScreen) ?? false

    func body(content: Content) -> some View {
        // In fullscreen there is no title-bar safe area, so don't ignore it
        // (and only the guide gets a spacer) — otherwise the top of the content
        // gets clipped under the auto-hide menubar.
        let hasSpacer = isFullScreen == (tab == .guide)
        // One structure for every tab: two would build the page's navigation
        // stack anew, and it would keep showing what the last tab had opened.
        VStack(spacing: 0) {
            if hasSpacer { Color.clear.frame(height: isFullScreen ? 48 : 15) }
            content
        }
        .ignoresSafeArea(.container, edges: hasSpacer && !isFullScreen ? .top : [])
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in
            isFullScreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
            isFullScreen = false
        }
    }
}
#endif
