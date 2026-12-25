//
//  TVFocusKeeper.swift
//  PVR Client
//
//  Keeps the focus of a tvOS list on one of its items
//

import SwiftUI

#if os(tvOS)
struct TVFocusKeeper<ID: Hashable>: ViewModifier {
    let ids: [ID]
    let focused: FocusState<ID?>.Binding

    func body(content: Content) -> some View {
        content.onChange(of: ids, initial: true) {
            guard let first = ids.first else {
                focused.wrappedValue = nil
                return
            }
            guard focused.wrappedValue.map({ !ids.contains($0) }) ?? true else { return }
            // Once the item exists.
            Task { focused.wrappedValue = first }
        }
    }
}

extension View {
    /// Focuses the first of `ids` when the list opens, and whenever the
    /// focused one goes away.
    func keepsFocus<ID: Hashable>(on ids: [ID], _ focused: FocusState<ID?>.Binding) -> some View {
        modifier(TVFocusKeeper(ids: ids, focused: focused))
    }
}
#endif
