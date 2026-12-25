//
//  MidnightActionCell.swift
//  nextpvr-apple-client
//
//  One icon cell of an action strip (channel cards, recording rows).
//  Hovering fills it with the accent field (or `hoverFill`) and inverts the
//  icon. A dimmed cell stays clickable only when `isEnabled`.
//

#if !os(tvOS)
import SwiftUI

struct MidnightActionCell: View {
    let systemImage: String
    let help: String
    var isEnabled = true
    var isBusy = false
    /// Nil uses the normal ink.
    var tint: Color?
    var hoverFill: Color?
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var isHot: Bool { isHovering && isEnabled && !isBusy }

    var body: some View {
        Button(action: action) {
            icon
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if isHot {
                        Rectangle().fill(
                            hoverFill.map(AnyShapeStyle.init) ?? AnyShapeStyle(MidnightGradients.field(colorScheme))
                        )
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isBusy)
        .opacity(isEnabled ? 1 : 0.35)
        .onHover { isHovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }

    @ViewBuilder
    private var icon: some View {
        if isBusy {
            ProgressView().controlSize(.small)
        } else {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isHot ? MidnightPalette.fieldInk : tint ?? MidnightPalette.ink)
        }
    }
}
#endif
