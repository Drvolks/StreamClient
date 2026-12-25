//
//  TVSettingsPopupLabel.swift
//  PVR Client
//
//  One choice of a Settings popup: a plate that inverts when focused. The
//  current value carries a check, a destructive option the danger colour.
//

import SwiftUI

#if os(tvOS)
struct TVSettingsPopupLabel: View {
    let option: SettingsPopupOption
    let isCancel: Bool

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        HStack(spacing: 12) {
            Text(option.title)
            Spacer(minLength: 0)
            if option.isCurrent && !option.isDestructive {
                Image(systemName: "checkmark")
                    .font(.system(size: Theme.scaledFont(18), weight: .heavy))
                    .foregroundStyle(isFocused ? MidnightPalette.selectedInk : MidnightPalette.accent)
            }
        }
        .font(.archivo(Theme.scaledFont(21), .extraBold))
        .foregroundStyle(ink)
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(plate)
        .overlay(alignment: .leading) {
            if isFocused {
                Rectangle().fill(option.isDestructive ? MidnightPalette.dangerInk : MidnightPalette.accent).frame(width: 6)
            }
        }
    }

    private var ink: Color {
        if option.isDestructive { return isFocused ? .white : MidnightPalette.danger }
        if isFocused { return MidnightPalette.selectedInk }
        return isCancel ? MidnightPalette.inkSoft : MidnightPalette.ink
    }

    private var plate: Color {
        guard isFocused else { return MidnightPalette.cellRest }
        return option.isDestructive ? MidnightPalette.danger : MidnightPalette.selectedBg
    }
}
#endif
