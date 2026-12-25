//
//  FilterToggleButton.swift
//  PVR Client
//
//  Shows or hides the filter panel
//

import SwiftUI

#if !os(tvOS)
struct FilterToggleButton: View {
    @Binding var isShown: Bool
    /// Whether a filter is set.
    let isActive: Bool

    private var symbol: String {
        isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease"
    }

    var body: some View {
        #if os(macOS)
        MacHeaderIconButton(
            systemImage: symbol, label: "Filters", tint: isActive ? MidnightPalette.accent : nil, action: toggle
        )
        #else
        Button(action: toggle) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isActive ? Theme.accent : Theme.textPrimary)
                .frame(width: 32, height: 32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isShown ? "Hide filters" : "Show filters")
        #endif
    }

    private func toggle() {
        withAnimation(.easeInOut(duration: Theme.animationDuration)) { isShown.toggle() }
    }
}
#endif
