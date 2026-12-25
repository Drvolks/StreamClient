//
//  Binding+Presentation.swift
//  PVR Client
//
//  Drives alerts, dialogs and covers from an optional
//

import SwiftUI

extension Binding {
    /// Whether there is a value. Setting it to false clears the value.
    func isPresent<Wrapped>() -> Binding<Bool> where Value == Wrapped? {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }

    /// Whether the value is `item`. Setting it to false clears the value.
    func isPresent<Wrapped: Identifiable>(_ item: Wrapped) -> Binding<Bool> where Value == Wrapped? {
        Binding<Bool>(get: { wrappedValue?.id == item.id }, set: { if !$0 { wrappedValue = nil } })
    }
}
