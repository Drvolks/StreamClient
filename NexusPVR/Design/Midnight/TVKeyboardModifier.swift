//
//  TVKeyboardModifier.swift
//  PVR Client
//
//  Has the system keyboard edit a text, from a button that shows it. The text is
//  entered in a hidden field that never takes the focus.
//

#if os(tvOS)
import SwiftUI
import UIKit

struct TVKeyboardModifier: ViewModifier {
    let prompt: String
    @Binding var text: String
    /// Set it to bring the keyboard up; it goes back to false with it.
    @Binding var isRequested: Bool
    let returnKey: UIReturnKeyType
    let isURL: Bool
    let onEditing: (Bool) -> Void

    func body(content: Content) -> some View {
        content.background(
            TVKeyboardField(
                text: $text, placeholder: prompt, requestFocus: $isRequested, returnKeyType: returnKey, isURL: isURL
            ) { isEditing in
                if !isEditing { isRequested = false }
                onEditing(isEditing)
            }
            .frame(width: 1, height: 1)
            .opacity(0)
            .allowsHitTesting(false)
        )
    }
}

extension View {
    func tvKeyboard(
        _ prompt: String, text: Binding<String>, isRequested: Binding<Bool>,
        returnKey: UIReturnKeyType = .search, isURL: Bool = false, onEditing: @escaping (Bool) -> Void = { _ in }
    ) -> some View {
        modifier(TVKeyboardModifier(
            prompt: prompt, text: text, isRequested: isRequested, returnKey: returnKey, isURL: isURL, onEditing: onEditing
        ))
    }
}
#endif
