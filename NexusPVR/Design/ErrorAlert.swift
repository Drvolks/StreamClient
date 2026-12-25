//
//  ErrorAlert.swift
//  PVR Client
//
//  Shows an error until it is dismissed
//

import SwiftUI

extension View {
    func errorAlert(_ message: Binding<String?>, title: String = "Error") -> some View {
        alert(title, isPresented: message.isPresent(), presenting: message.wrappedValue) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }
}
