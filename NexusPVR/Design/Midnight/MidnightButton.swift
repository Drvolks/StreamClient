//
//  MidnightButton.swift
//  PVR Client
//
//  A page or header button (Midnight): outlined, or on the accent field for the
//  main action
//

import SwiftUI

struct MidnightButton: View {
    let title: String
    var systemImage: String?
    var isPrimary = false
    var isDestructive = false
    var isBusy = false
    let action: () -> Void

    var body: some View {
        #if os(tvOS)
        Button(action: action) {
            TVMidnightOutlineLabel(
                title: title, systemImage: systemImage, isDestructive: isDestructive, isBusy: isBusy
            )
        }
        .buttonStyle(TVMidnightButtonStyle(focusScale: 1.04))
        .disabled(isBusy)
        #else
        if isPrimary {
            button.buttonStyle(MidnightFieldButtonStyle())
        } else {
            button.buttonStyle(MidnightOutlineButtonStyle(isDestructive: isDestructive))
        }
        #endif
    }

    #if !os(tvOS)
    private var button: some View {
        Button(action: action) {
            if isBusy {
                ProgressView().controlSize(.small)
            } else if let systemImage {
                Label(title, systemImage: systemImage)
            } else {
                Text(title)
            }
        }
        .disabled(isBusy)
    }
    #endif
}
