//
//  MacStepper.swift
//  PVR Client
//
//  Back and forward by a day or a week, in a macOS page's header
//

import SwiftUI

#if os(macOS)
struct MacStepper<Label: View>: View {
    private let unit: String
    private let canGoBack: Bool
    private let onMove: (Int) -> Void
    private let label: Label?

    /// `label` sits between the two buttons.
    init(unit: String, canGoBack: Bool, onMove: @escaping (Int) -> Void, @ViewBuilder label: () -> Label) {
        self.unit = unit
        self.canGoBack = canGoBack
        self.onMove = onMove
        self.label = label()
    }

    var body: some View {
        HStack(spacing: 0) {
            button("chevron.left", label: "Previous \(unit)", by: -1)
                .disabled(!canGoBack)
                .opacity(canGoBack ? 1 : 0.45)
            rule
            if let label {
                label
                rule
            }
            button("chevron.right", label: "Next \(unit)", by: 1)
        }
        .frame(height: MacGuideHeaderMetrics.searchHeight)
        .midnightOutline()
        .fixedSize()
    }

    private var rule: some View {
        Rectangle().fill(MidnightPalette.line).frame(width: 1)
    }

    private func button(_ systemImage: String, label: String, by offset: Int) -> some View {
        Button { onMove(offset) } label: {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(MidnightPalette.ink)
                .frame(width: 30, height: MacGuideHeaderMetrics.searchHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

extension MacStepper where Label == Never {
    init(unit: String, canGoBack: Bool, onMove: @escaping (Int) -> Void) {
        self.unit = unit
        self.canGoBack = canGoBack
        self.onMove = onMove
        label = nil
    }
}
#endif
