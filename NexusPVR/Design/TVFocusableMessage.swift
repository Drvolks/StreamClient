//
//  TVFocusableMessage.swift
//  PVR Client
//
//  On tvOS, lets an empty page take the focus, or the remote could not leave it
//

import SwiftUI

extension View {
    @ViewBuilder
    func tvOSFocusableEmptyState() -> some View {
        #if os(tvOS)
        Button(action: {}) {
            contentShape(Rectangle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
        .focusable(true)
        #else
        self
        #endif
    }
}
