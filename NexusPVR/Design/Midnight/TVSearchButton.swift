//
//  TVSearchButton.swift
//  PVR Client
//
//  Shows the query, and brings up the system keyboard to edit it.
//

import SwiftUI

#if os(tvOS)
struct TVSearchButton: View {
    let prompt: String
    @Binding var text: String
    var width: CGFloat?
    let identifier: String

    @State private var requestsKeyboard = false

    var body: some View {
        Button {
            requestsKeyboard = true
        } label: {
            TVSearchPill(prompt: prompt, text: text, maxWidth: width)
        }
        .buttonStyle(TVMidnightButtonStyle(focusScale: 1))
        .accessibilityIdentifier(identifier)
        .tvKeyboard(prompt, text: $text, isRequested: $requestsKeyboard)
    }
}
#endif
