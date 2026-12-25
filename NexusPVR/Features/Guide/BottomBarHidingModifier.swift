//
//  BottomBarHidingModifier.swift
//  PVR Client
//
//  Hides the bar at the bottom while scrolling down
//

import SwiftUI

#if os(iOS)
struct BottomBarHidingModifier: ViewModifier {
    @EnvironmentObject private var appState: AppState
    /// Where the last scroll down got to.
    @State private var lowestY: CGFloat = 0

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { old, new in
            // UI tests look for the bar's buttons.
            guard !appState.isUITesting else { return }
            if new - old > 5 {
                lowestY = new
                setHidden(true)
            } else if new - old < -5, lowestY - new > 80 {
                // Only a sustained scroll up brings it back.
                setHidden(false)
            }
        }
    }

    private func setHidden(_ isHidden: Bool) {
        guard appState.isBottomBarHidden != isHidden else { return }
        withAnimation(.easeInOut(duration: 0.25)) { appState.isBottomBarHidden = isHidden }
    }
}
#endif
